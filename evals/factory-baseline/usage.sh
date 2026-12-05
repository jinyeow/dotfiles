#!/bin/bash
# usage.sh TRANSCRIPT.jsonl: token totals and wall time for one subagent run.
jq -s '
  [ .[] | select(.type=="assistant" and .message.usage) | {id: .message.id, u: .message.usage} ]
  | unique_by(.id) | map(.u) as $u
  | { turns: ($u|length),
      input: ($u|map(.input_tokens // 0)|add), output: ($u|map(.output_tokens // 0)|add),
      cache_read: ($u|map(.cache_read_input_tokens // 0)|add),
      cache_write: ($u|map(.cache_creation_input_tokens // 0)|add) }' "$1"
jq -rs '[.[] | .timestamp // empty] | "wall: \(.[0]) -> \(.[-1])"' "$1"
