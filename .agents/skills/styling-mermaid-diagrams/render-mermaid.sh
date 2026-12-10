#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s input.mmd [output.png]\n' "${0##*/}" >&2
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage
  exit 2
fi

input=$1
if [[ ! -f $input ]]; then
  printf 'Input file not found: %s\n' "$input" >&2
  exit 1
fi

if ! command -v mmdc >/dev/null 2>&1; then
  printf 'Mermaid CLI (mmdc) is required but was not found in PATH.\n' >&2
  exit 127
fi

output=${2:-"${input%.*}.png"}
if [[ -e $output && $input -ef $output ]]; then
  printf 'Output path must not overwrite the Mermaid source.\n' >&2
  exit 2
fi

config_dir=$(mktemp -d)
cleanup() {
  rm -f -- "$config_dir/mermaid.json" "$config_dir/puppeteer.json"
  rmdir -- "$config_dir"
}
trap cleanup EXIT

cat >"$config_dir/mermaid.json" <<'JSON'
{
  "theme": "base",
  "look": "classic",
  "flowchart": {
    "curve": "step",
    "nodeSpacing": 45,
    "rankSpacing": 70
  },
  "themeCSS": ".nodeLabel, .edgeLabel, .messageText, .actor, .loopText, .noteText { font-weight: 700 !important; font-family: \"Ubuntu Sans\" !important; } .node rect, .cluster rect, .actor { rx: 6px; ry: 6px; } .edgePath .path, .actor-line, .messageLine0, .messageLine1 { stroke: #a8a8b2 !important; } marker path { fill: #a8a8b2 !important; stroke: #a8a8b2 !important; }",
  "themeVariables": {
    "darkMode": true,
    "background": "#1a1b26",
    "primaryColor": "#24283b",
    "primaryTextColor": "#c0caf5",
    "primaryBorderColor": "#7aa2f7",
    "lineColor": "#a8a8b2",
    "secondaryColor": "#1f2335",
    "tertiaryColor": "#292e42",
    "clusterBkg": "#1f2335",
    "clusterBorder": "#414868",
    "titleColor": "#c0caf5",
    "edgeLabelBackground": "#1a1b26",
    "fontFamily": "Ubuntu Sans",
    "actorBkg": "#24283b",
    "actorBorder": "#7aa2f7",
    "actorTextColor": "#c0caf5",
    "actorLineColor": "#a8a8b2",
    "signalColor": "#a8a8b2",
    "signalTextColor": "#c0caf5",
    "labelBoxBkgColor": "#1f2335",
    "labelBoxBorderColor": "#414868",
    "labelTextColor": "#c0caf5",
    "loopTextColor": "#c0caf5",
    "noteBorderColor": "#414868",
    "noteBkgColor": "#1f2335",
    "noteTextColor": "#c0caf5",
    "activationBorderColor": "#7aa2f7",
    "activationBkgColor": "#24283b",
    "sequenceNumberColor": "#1a1b26"
  }
}
JSON

cat >"$config_dir/puppeteer.json" <<'JSON'
{
  "args": [
    "--no-sandbox"
  ]
}
JSON

mmdc \
  -i "$input" \
  -o "$output" \
  -s 5 \
  -b '#1a1b26' \
  -c "$config_dir/mermaid.json" \
  -p "$config_dir/puppeteer.json"
