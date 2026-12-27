#!/bin/zsh
# Zips the Office template sources into real .docx, .xlsx and .pptx files.
# Usage: pack-templates.sh <output folder>
set -euo pipefail

ROOT="${0:A:h:h}"
OUT="${1:?usage: pack-templates.sh <output folder>}"
mkdir -p "$OUT"

pack() {
    local source="$ROOT/Resources/Templates/$1" target="$OUT/$2"
    shift 2
    rm -f "$target"
    # [Content_Types].xml goes first, as Office expects.
    (cd "$source" && zip -X -q -r "$target" '[Content_Types].xml' "$@" -x '*.DS_Store')
}
pack Word Blank.docx _rels word

# The same document on A4, for the regions that use it. Only the page size differs.
A4="$(mktemp -d)"
trap 'rm -r "$A4"' EXIT
cp "$OUT/Blank.docx" "$A4/Blank-A4.docx"
mkdir "$A4/word"
sed 's/w:w="12240" w:h="15840"/w:w="11906" w:h="16838"/' "$ROOT/Resources/Templates/Word/word/document.xml" > "$A4/word/document.xml"
grep -q 'w:w="11906" w:h="16838"' "$A4/word/document.xml"
(cd "$A4" && zip -X -q Blank-A4.docx word/document.xml)
mv "$A4/Blank-A4.docx" "$OUT/Blank-A4.docx"
pack Excel Blank.xlsx _rels xl
pack PowerPoint Blank.pptx _rels ppt
