
zip -r cycling_stats_source.zip \
  app.py \
  requirements.txt \
  schema.sql \
  core/ \
  routes/ \
  scripts/ \
  static/ \
  templates/ \
  -x "*/__pycache__/*" \
     "*.pyc" \
     "*/.DS_Store" \
     "*/node_modules/*" \
     "*/venv/*" \
     "*/.env*" \
     "*/secrets/*" \
     "*/tokens/*" \
     "scripts/*backfill*" \
     "scripts/*test*" \
     "scripts/force_rerun_all_analytics.py" \
     "scripts/reclassify_all.py" \
     "scripts/timezone_fixer.py" \
     "static/images/*" \
     "requirements.txt"
