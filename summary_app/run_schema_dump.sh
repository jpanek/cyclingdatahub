pg_dump -h localhost -p 5432 \
  -U cycling_stats \
  -d db_cycling_data \
  --schema-only --no-owner --no-acl \
  > schema_full.sql