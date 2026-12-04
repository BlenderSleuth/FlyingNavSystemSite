#!/usr/bin/env bash
# Adds the 1.x docs (V1/) to the built site at /v1/, and redirects the old 1.x page URLs there.
# Run after `zensical build`, from the repository root.
set -euo pipefail

cp -r V1 site/v1

# The 2.0 site uses folder URLs (/usage/), so the 1.x page names are free.
# index.html is skipped: the root is the 2.0 Home, which links to the 1.x docs.
for page in V1/*.html; do
  name=$(basename "$page")
  [ "$name" = "index.html" ] && continue
  cat > "site/$name" <<EOF
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Moved to the 1.x documentation</title>
<meta http-equiv="refresh" content="0; url=v1/$name">
<script>location.replace("v1/$name" + location.hash);</script>
</head>
<body>
<p>This page has moved to the <a href="v1/$name">1.x documentation</a>.</p>
</body>
</html>
EOF
done
