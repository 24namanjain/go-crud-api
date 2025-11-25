# Index Validation Queries

Quick reference SQL queries to validate database indexes.

## Check if indexes exist

```sql
SELECT 
  indexname,
  indexdef
FROM pg_indexes 
WHERE tablename = 'storage' AND indexname LIKE 'idx_storage%'
ORDER BY indexname;
```

## Check index sizes and types

```sql
SELECT 
  i.indexname,
  pg_size_pretty(pg_relation_size(i.indexname::regclass)) as size,
  am.amname as index_type
FROM pg_indexes i
JOIN pg_class c ON c.relname = i.indexname
JOIN pg_am am ON am.oid = c.relam
WHERE i.tablename = 'storage' AND i.indexname LIKE 'idx_storage%'
ORDER BY i.indexname;
```

## Check index usage statistics

```sql
SELECT 
  indexrelname as index_name,
  idx_scan as total_scans,
  idx_tup_read as tuples_read,
  idx_tup_fetch as tuples_fetched,
  CASE 
    WHEN idx_scan > 0 THEN ROUND((idx_tup_read::numeric / idx_scan), 2)
    ELSE 0
  END as avg_tuples_per_scan,
  pg_size_pretty(pg_relation_size(indexrelid)) as index_size
FROM pg_stat_user_indexes 
WHERE relname = 'storage' AND indexrelname LIKE 'idx_storage%'
ORDER BY idx_scan DESC;
```

## Test BTree index usage

```sql
EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT key, value 
FROM storage 
WHERE collection = 'catalogs' AND key LIKE 'catalog_%_alchemy'
LIMIT 10;
```

**Expected**: Should show `Index Scan using idx_storage_catalog_alchemy`

## Test COUNT query (Index Only Scan)

```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*) 
FROM storage 
WHERE collection = 'catalogs' AND key LIKE 'catalog_%_alchemy';
```

**Expected**: Should show `Index Only Scan using idx_storage_catalog_alchemy`

## Test GIN index usage

```sql
EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
SELECT key 
FROM storage 
WHERE collection = 'catalogs' 
  AND value::jsonb @> '{"items": [{"item_id": "SWALLOW"}]}';
```

**Expected**: May use GIN index or collection index depending on data size

## Check table statistics

```sql
SELECT 
  COUNT(*) as total_rows,
  COUNT(DISTINCT key) as unique_keys
FROM storage 
WHERE collection = 'catalogs' AND key LIKE 'catalog_%_alchemy';
```

## Quick Commands

**Connect to database:**
```bash
docker compose exec postgres psql -U postgres -d nakama
```

**Connection URL:**
```
postgresql://postgres:localdb@localhost:5433/nakama?sslmode=disable
```

**Run validation script:**
```bash
./test/run-tests.sh 3,4,5
```

