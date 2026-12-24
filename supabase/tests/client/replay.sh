#!/usr/bin/env bash
# Sends the recorded requests of the iOS client (requests.json, checked by ClientRequestTests) to
# the local Supabase stack and looks at what they leave behind. Run by `make verify-client-requests`.
set -euo pipefail

: "${API_URL:?Run through make verify-client-requests}" "${PUBLISHABLE_KEY:?}"
case "$API_URL" in
    http://127.0.0.1:* | http://localhost:*) ;;
    *) echo "Only for the local stack, not $API_URL"; exit 1 ;;
esac

recorded="$(dirname "$0")/requests.json"
answer="$(mktemp)"
trap 'rm -f "$answer"' EXIT
failures=0

pass() { echo "ok    $1"; }
fail() {
    echo "FAIL  $1"
    failures=$((failures + 1))
}
expect() { # label, actual, expected
    if [ "$2" = "$3" ]; then pass "$1"; else fail "$1: got $2, expected $3"; fi
}

# Sets STATUS and ANSWER. An empty body sends none.
call() { # token, method, target, body, further curl arguments
    local token="$1" method="$2" target="$3" body="$4"
    shift 4
    if [ -n "$body" ]; then set -- "$@" --data-binary "$body"; fi
    STATUS="$(curl -sS --globoff --max-time 20 -o "$answer" -w '%{http_code}' -X "$method" \
        -H "apikey: $PUBLISHABLE_KEY" -H "Authorization: Bearer $token" "$@" "$API_URL$target")"
    ANSWER="$(cat "$answer")"
}

# For the setup and for reading back: stops when refused, since nothing after it would mean much.
must() { # arguments of call
    call "$@" -H 'Content-Type: application/json'
    if [ "${STATUS:0:1}" != 2 ]; then
        echo "FAIL  $2 $3: $STATUS $ANSWER"
        exit 1
    fi
}

sign_up() { # name; sets TOKEN and USER_ID
    must "$PUBLISHABLE_KEY" POST /auth/v1/signup \
        "{\"email\":\"$1-$RANDOM$RANDOM@example.test\",\"password\":\"local-only-$RANDOM$RANDOM\"}"
    TOKEN="$(jq -r .access_token <<<"$ANSWER")"
    USER_ID="$(jq -r .user.id <<<"$ANSWER")"
}

# The recorded request with real ids: "me" is whoever sends it, "partner" the other member.
request() { # actor, index
    local me="$owner_id" other="$partner_id"
    case "$1" in
        partner) me="$partner_id" other="$owner_id" ;;
        outsider) me="$outsider_id" ;;
    esac
    # The client writes ids in capitals in some places and in lower case in others.
    jq -c --argjson index "$2" --arg household "$household_id" --arg me "$me" --arg other "$other" '
        . as $all | .requests[$index] | walk(if type == "string" then
            gsub($all.household; $household; "i") | gsub($all.me; $me; "i")
            | gsub($all.partner; $other; "i") else . end)' "$recorded"
}

token_of() {
    case "$1" in
        owner) echo "$owner" ;;
        partner) echo "$partner" ;;
        outsider) echo "$outsider" ;;
    esac
}

# Sets REQUEST, TARGET, STATUS and ANSWER.
replay() { # actor, index
    REQUEST="$(request "$1" "$2")"
    TARGET="$(jq -r '.path + (if .query == "" then "" else "?" + .query end)' <<<"$REQUEST")"
    local headers=() header
    while IFS= read -r header; do headers+=(-H "$header"); done \
        < <(jq -r '.headers | to_entries[] | "\(.key): \(.value)"' <<<"$REQUEST")
    call "$(token_of "$1")" "$(jq -r .method <<<"$REQUEST")" "$TARGET" \
        "$(jq -c '.body // empty' <<<"$REQUEST")" "${headers[@]}"
}

# The rows the last replayed request was about. An update that matches nothing also answers 204,
# so a status alone says little.
rows() { # actor
    local target="$TARGET"
    if [ "$(jq -r .method <<<"$REQUEST")" = POST ]; then
        target="$(jq -r '(if .path | endswith("budget_settings") then "household_id" else "id" end)
            as $key | "\(.path)?\($key)=in.(\([.body[][$key]] | join(",")))"' <<<"$REQUEST")"
    fi
    must "$(token_of "$1")" GET "$target" ""
}

# How many rows of the request do not hold what was sent. Zero is right.
missing() { # rows
    jq -n --argjson request "$REQUEST" --argjson rows "$1" '
        # The server writes ids in lower case and times in its own format.
        def comparable: if type != "string" then .
            elif test("^[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}$") then ascii_downcase
            else sub("^(?<time>[0-9-]+T[0-9:]+)(\\.[0-9]+)?(Z|\\+00:00)$"; "\(.time)Z") end;
        # Left empty by earlier versions and then decided by the server.
        def decided_by_server($sent): $sent.value == null
            and ($sent.key == "created_at" or $sent.key == "from_shared_money");
        def holds($sent): . as $row | $sent | to_entries | all(
            decided_by_server(.) or (.value | comparable) == ($row[.key] | comparable));
        if $request.method == "PATCH" then
            # Every id in the filter except that of the household.
            ([$request.query | scan("[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}")] | length - 1)
                - ([$rows[] | select(holds($request.body))] | length)
        else
            [$request.body[] as $sent
                | select($rows | any(holds($sent)) | not)] | length
        end'
}

# Sends a write and checks that its values are stored.
write() { # actor, index, label
    replay "$1" "$2"
    if [ "${STATUS:0:1}" != 2 ]; then
        fail "$3: $(jq -r .method <<<"$REQUEST") $TARGET: $STATUS $ANSWER"
        return
    fi
    rows "$1"
    if [ "$(missing "$ANSWER")" = 0 ]; then
        pass "$3"
    else
        fail "$3: accepted but not stored. Sent $(jq -c .body <<<"$REQUEST"), found $ANSWER"
    fi
}

step() { jq -r --argjson index "$1" '.requests[$index].step' "$recorded"; }
indexes() { # jq condition
    jq -r ".requests | to_entries[] | select(.value | $1) | .key" "$recorded"
}
index_of() { indexes ".step == \"$1\""; }
sent_id() { # step: the id of its first record
    jq -r --arg step "$1" '.requests[] | select(.step == $step) | .body[0].id' "$recorded"
}
column() { # token, table, filter, column
    must "$1" GET "/rest/v1/$2?$3&select=$4" ""
    jq -c "[.[].$4]" <<<"$ANSWER"
}

curl -sS --retry 30 --retry-delay 1 --retry-all-errors --fail -o /dev/null \
    -H "apikey: $PUBLISHABLE_KEY" "$API_URL/auth/v1/health"

# A household of two, and somebody who does not belong to it.
sign_up owner; owner="$TOKEN" owner_id="$USER_ID"
sign_up partner; partner="$TOKEN" partner_id="$USER_ID"
sign_up outsider; outsider="$TOKEN" outsider_id="$USER_ID"
must "$owner" POST /rest/v1/rpc/create_household '{"household_name":"Deneme"}'
household_id="$(jq -r .id <<<"$ANSWER")"
must "$owner" POST /rest/v1/rpc/create_invite '{}'
must "$partner" POST /rest/v1/rpc/accept_invite \
    "$(jq -c '{invite_code: .[0].code, member_name: "Ece"}' <<<"$ANSWER")"
expect "the partner joins" "$(jq -r . <<<"$ANSWER")" "$household_id"

echo "== Every write, sent twice as after a lost answer"
for index in $(indexes '.method == "POST" and .step != "snapshot" or .method == "PATCH"'); do
    write owner "$index" "$(step "$index")"
    write owner "$index" "$(step "$index"), again"
done

echo "== The same event on the partner's phone"
for name in "payStatement fromAccount" "saveExpense ofBill" "moveStock bought"; do
    write partner "$(index_of "$name")" "$name, by the partner"
done

echo "== What is left"
replay owner "$(index_of snapshot)"
expect "the snapshot is answered" "$STATUS" 200
snapshot="$(jq -S . <<<"$ANSWER")"
expect "it is that of the household" "$(jq -r .household.id <<<"$snapshot")" "$household_id"
balance() { jq --arg name "$1" '.accounts[] | select(.name == $name) | .balance_kurus' <<<"$snapshot"; }
# 100000 - 20000 statement - 10000 transfer - 12500 groceries - 30000 bill
expect "balance: every movement counts once" "$(balance Banka)" 27500
expect "balance: the transfer arrived" "$(balance Birikim)" 10000
expect "balance: personal spending" "$(balance Cüzdan)" 3000
expect "one bill paid on two phones is one expense" \
    "$(column "$owner" expenses "subscription_id=eq.$(sent_id saveSubscription)" amount_kurus)" "[30000]"
expect "the stock moved once per event" \
    "$(column "$owner" stock_items "id=eq.$(sent_id saveStock)" quantity)" "[2]"
expect "spending without a mark is known to be from the shared account" \
    "$(column "$owner" expenses "id=eq.$(sent_id "saveExpense queuedByEarlierVersion")" from_shared_money)" \
    "[true]"
expect "the partner does not see personal spending" \
    "$(column "$partner" expenses "id=eq.$(sent_id "saveExpense personal")" id)" "[]"
expect "the partner does not see a personal account" \
    "$(column "$partner" accounts "id=eq.$(sent_id "saveAccount personal")" id)" "[]"

echo "== Somebody outside the household"
replay outsider "$(index_of snapshot)"
expect "no snapshot" "$STATUS $ANSWER" "200 null"
replay outsider "$(index_of allExpenses)"
expect "no expenses" "$STATUS $ANSWER" "200 []"
for index in $(indexes '.method == "POST" and .step != "snapshot"'); do
    replay outsider "$index"
    case "$STATUS" in
        401 | 403 | 409) pass "$(step "$index") is refused" ;;
        *) fail "$(step "$index") by an outsider: $STATUS $ANSWER" ;;
    esac
done
# These match no row for an outsider, which is an answer without an error.
for index in $(indexes '.method == "PATCH" or .method == "DELETE"'); do replay outsider "$index"; done
replay owner "$(index_of snapshot)"
if [ "$(jq -S . <<<"$ANSWER")" = "$snapshot" ]; then
    pass "nothing changed for the household"
else
    fail "an outsider changed the household"
    diff <(echo "$snapshot") <(jq -S . <<<"$ANSWER") || true
fi

echo "== Every deletion, sent twice"
for index in $(indexes '.method == "DELETE"'); do
    name="$(step "$index")"
    REQUEST="$(request owner "$index")"
    TARGET="$(jq -r '.path + "?" + .query' <<<"$REQUEST")"
    rows owner
    wanted="$(jq '[.query | scan("[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}")] | length - 1' <<<"$REQUEST")"
    expect "$name: the rows are there" "$(jq length <<<"$ANSWER")" "$wanted"
    for time in first second; do
        replay owner "$index"
        if [ "${STATUS:0:1}" != 2 ]; then fail "$name, $time time: $STATUS $ANSWER"; fi
    done
    rows owner
    expect "$name: gone" "$ANSWER" "[]"
done
# The second phone finishes the same cart after the first one did.
replay partner "$(index_of "delete shopping")"
expect "delete shopping, by the partner" "$STATUS" 204
expect "spending stays marked as shared after its account is gone" \
    "$(column "$owner" expenses "id=eq.$(sent_id "saveExpense ofBill")" from_shared_money)" "[true]"

echo "== The export reads more expenses than fit in one answer"
many="$(request owner "$(index_of "saveExpense queuedByEarlierVersion")" | jq -c '
    .body[0] as $one | [range(1000; 1250) | . as $number | $one + {account_id: null,
        id: "00000000-0000-4000-8000-\("00000000\($number)")"}]')"
must "$owner" POST /rest/v1/expenses "$many"
replay owner "$(index_of allExpenses)"
first="$(jq length <<<"$ANSWER")"
if [ "$first" -lt 252 ]; then
    pass "a page may be shorter than asked for: $first of 252"
fi
# The way SupabaseHouseholdDataRepository.allExpenses goes on: until a page is empty.
read_so_far=0
while :; do
    must "$owner" GET "${TARGET/offset=0/offset=$read_so_far}" ""
    page="$(jq length <<<"$ANSWER")"
    [ "$page" -gt 0 ] || break
    read_so_far=$((read_so_far + page))
done
expect "all of them are read" "$read_so_far" 252

echo
if [ "$failures" -gt 0 ]; then
    echo "$failures checks failed"
    exit 1
fi
echo "The server accepts what the client sends."
