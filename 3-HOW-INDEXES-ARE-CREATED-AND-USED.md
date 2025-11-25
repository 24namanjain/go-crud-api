# How Indexes Are Created and Used

## Index Creation Flow

### 1. Module Initialization (`main.go`)

When Nakama starts, it calls `InitModule()`:

```go
func InitModule(ctx context.Context, logger runtime.Logger, db *sql.DB, nk runtime.NakamaModule, initializer runtime.Initializer) error {
    // Create indexes on PostgreSQL
    if err := repo.CreateIndexes(ctx, db, logger); err != nil {
        return err
    }
    // ... register RPC handlers
}
```

### 2. Index Creation (`repo/index.go`)

Three indexes are created automatically:

#### A. BTree Index (for collection + key pattern)
```go
CREATE INDEX idx_storage_catalog_alchemy 
ON storage (collection, key) 
WHERE collection = 'catalogs' AND key LIKE 'catalog_%_alchemy'
```

**Purpose**: Fast filtering by collection and key pattern
**Used in**: `ListCatalogs()`, `SearchAlchemyItems()` base queries

#### B. GIN Index (for JSONB value)
```go
CREATE INDEX idx_storage_value_gin 
ON storage USING GIN (value)
WHERE collection = 'catalogs'
```

**Purpose**: Full-text search within JSONB values
**Ready for**: JSONB containment queries

#### C. GIN Index (for item_id in JSONB)
```go
CREATE INDEX idx_storage_item_id 
ON storage USING GIN ((value::jsonb))
WHERE collection = 'catalogs' AND key LIKE 'catalog_%_alchemy'
```

**Purpose**: Fast lookup of specific item_id within JSON arrays
**Used in**: `SearchAlchemyItems()` when searching by item_id

## Index Usage in Code

### 1. BTree Index Usage

**Location**: `service/alchemy.go` - `ListCatalogs()`

```go
query := `SELECT DISTINCT key FROM storage 
          WHERE collection = $1 AND key LIKE $2 
          ORDER BY key LIMIT $3 OFFSET $4`
```

PostgreSQL automatically uses `idx_storage_catalog_alchemy` because:
- Query filters by `collection = 'catalogs'`
- Query filters by `key LIKE 'catalog_%_alchemy'`
- Both conditions match the index WHERE clause

**Query Plan**: `Index Only Scan using idx_storage_catalog_alchemy`

### 2. GIN Index Usage

**Location**: `service/alchemy.go` - `SearchAlchemyItems()`

When searching by `item_id`:

```go
if req.ItemID != "" {
    // Build JSONB query
    jsonbQuery := map[string]interface{}{
        "items": []map[string]interface{}{
            {"item_id": req.ItemID},
        },
    }
    jsonbBytes, _ := json.Marshal(jsonbQuery)
    
    // Use JSONB containment operator (@>)
    conditions = append(conditions, fmt.Sprintf("value::jsonb @> $%d::jsonb", argIndex))
    args = append(args, string(jsonbBytes))
}
```

**SQL Generated**:
```sql
SELECT key, value FROM storage 
WHERE collection = 'catalogs' 
  AND key LIKE 'catalog_%_alchemy'
  AND value::jsonb @> '{"items": [{"item_id": "SWALLOW"}]}'::jsonb
```

PostgreSQL uses `idx_storage_item_id` GIN index because:
- The `@>` operator is optimized for GIN indexes
- The query matches the index WHERE clause

**Query Plan**: `Bitmap Index Scan using idx_storage_item_id`

## Complete Request Flow

```
1. Client Request
   ↓
2. Nakama HTTP API (port 7350)
   ↓
3. RPC Handler (routes/handlers.go)
   ↓
4. Service Layer (service/alchemy.go)
   ↓
5. Repository Layer (repo/storage.go or direct DB query)
   ↓
6. PostgreSQL (with indexes)
   ↓
7. Response back to client
```

## Example: Search Request Flow

```
Client: POST /v2/rpc/search_alchemy_items?unwrap
Body: {"item_id": "SWALLOW", "catalog_id": "test"}

↓

Handler: SearchAlchemyItemsRPC()
  - Parses JSON payload
  - Calls service.SearchAlchemyItems()

↓

Service: SearchAlchemyItems()
  - Builds SQL query with conditions
  - Adds GIN index condition: value::jsonb @> '{"items": [{"item_id": "SWALLOW"}]}'
  - Executes: db.QueryContext(ctx, query, args...)

↓

PostgreSQL:
  - Analyzes query
  - Chooses idx_storage_item_id GIN index
  - Executes: Bitmap Index Scan
  - Returns matching rows

↓

Service: 
  - Unmarshals JSONB results
  - Filters by additional criteria
  - Returns items

↓

Handler:
  - Formats response
  - Returns JSON to client
```

## Index Performance

**Without indexes**: Full table scan (slow, O(n))
**With BTree index**: Index scan (< 1ms, O(log n))
**With GIN index**: Bitmap scan (< 1ms for JSONB queries)

## Verification

Check if indexes are being used:

```sql
EXPLAIN ANALYZE 
SELECT key FROM storage 
WHERE collection = 'catalogs' AND key LIKE 'catalog_%_alchemy';
```

Look for: `Index Scan` or `Index Only Scan` in the output.

Check usage statistics:

```sql
SELECT indexrelname, idx_scan, idx_tup_read 
FROM pg_stat_user_indexes 
WHERE relname = 'storage';
```

