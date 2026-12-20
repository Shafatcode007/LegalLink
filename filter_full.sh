#!/bin/bash
cd /mnt/d/LegalLink
rm -rf .git-rewrite
export FILTER_BRANCH_SQUELCH_WARNING=1
git filter-branch --tree-filter '
if [ -f edge/worker/wrangler.toml ]; then
  sed -i "s/HF_API_KEY = .*/HF_API_KEY = \"REPLACE_WITH_YOUR_HF_API_KEY\"/" edge/worker/wrangler.toml
  sed -i "s/GOOGLE_API_KEY = .*/GOOGLE_API_KEY = \"REPLACE_WITH_YOUR_GOOGLE_API_KEY\"/" edge/worker/wrangler.toml
fi
if [ -f test_gemini_direct.py ]; then
  sed -i "s/HF_API_KEY = .*/HF_API_KEY = \"REPLACE_WITH_YOUR_HF_API_KEY\"/" test_gemini_direct.py
fi
if [ -f test_gemini_final.py ]; then
  sed -i "s/HF_API_KEY = .*/HF_API_KEY = \"REPLACE_WITH_YOUR_GOOGLE_API_KEY\"/" test_gemini_final.py
fi
' -- main feat/week4-worker-recovery