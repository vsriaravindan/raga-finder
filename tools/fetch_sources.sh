#!/usr/bin/env bash
# Re-download the public raga references used by tools/build_ragas.py.
# Usage: bash tools/fetch_sources.sh   (then: python3 tools/build_ragas.py)
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p research/sources
cd research/sources

UA="RagaLensDataBuilder/1.0 (https://github.com/vsriaravindan/raga-finder)"

echo "Downloading Wikipedia 'List of Janya ragas' wikitext (CC BY-SA 4.0)..."
curl -sS -A "$UA" "https://en.wikipedia.org/w/api.php?action=query&prop=revisions&rvprop=content&rvslots=main&titles=List%20of%20Janya%20ragas&format=json&formatversion=2&redirects=1" \
  | python3 -c "import json,sys; d=json.load(sys.stdin); sys.stdout.write(d['query']['pages'][0]['revisions'][0]['slots']['main']['content'])" \
  > wiki_janya.txt

echo "Downloading ragaexplorer-api fixtures (cross-check tables)..."
curl -sS -L -o melakarta_ragas.json "https://raw.githubusercontent.com/undramatized/ragaexplorer-api/master/ragas/fixtures/melakarta_ragas.json"
curl -sS -L -o janya_ragas.json "https://raw.githubusercontent.com/undramatized/ragaexplorer-api/master/ragas/fixtures/janya_ragas.json"

echo "Done. Files in research/sources/:"
ls -la
