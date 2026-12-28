#!/usr/bin/env bash
# The names and versions in rtly.lock of the project in $1.
locked() {
  (cd "$1" && rtly list --json) | jq -r '.packages[] | "\(.name) \(.version)"' | tr -d '\r'
}

# The lock is untrusted: nothing that could be read as a flag or markup.
safe() {
  [[ $1 =~ ^[a-z0-9]([a-z0-9._-]*/[a-z0-9._-]+)+$ ]] || return 1
  [[ $2 =~ ^[0-9][0-9A-Za-z.+-]*$ && $3 =~ ^[0-9][0-9A-Za-z.+-]*$ ]]
}

kinds='
    def kind:
      if .text | startswith("new property ") then "New"
      elif .text | test(": [a-z]+ before, now missing$") then "Gone"
      elif .text | test("^[^\n]*: (says|statement|scope|covers) changed, check it is not weaker\n")
        then "Changed, please check"
      elif .weaker then "Weaker"
      else "Stronger or no weaker" end;'

render() {
  jq -r "$@" "$kinds"'
    ["Weaker", "Gone", "Changed, please check", "Stronger or no weaker", "New"][] as $kind
    | [.changes[] | select(kind == $kind and (kind != "New" or $new))]
    | select(length > 0)
    | $kind, (.[] | "- " + (.text | if $ARGS.named.raw then . else @html end))'
}

# One word for all changes of a package, the worst first.
overall() {
  jq -r "$kinds"'
    [.changes[] | kind] as $kinds
    | if any($kinds[]; . == "Weaker" or . == "Gone") then "weaker"
      elif any($kinds[]; . == "Changed, please check") then "check"
      elif any(.changes[]; (.weaker | not) and (.text
        | test("^new property [^\n]*: proved$|: [a-z]+ before, now [a-z]+$|^(holes|axioms): "))) then "stronger"
      else "same" end' | tr -d '\r'
}
