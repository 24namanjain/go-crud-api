# How Search Works - Simplified Explanation

## Overview

The search functionality uses **PostgreSQL indexes** to filter data directly in the database, not in application code. This makes searches fast and scalable.

## The Big Picture

```
User Request → API → Search Function → PostgreSQL (with indexes) → Filtered Results
```

All filtering happens in PostgreSQL using indexes. No application-level filtering needed.

## Data Structure

Each catalog stores items as JSON in a single database row:

```json
{
  "items": [
    {
      "item_id": "SWALLOW",
      "name": "Swallow Potion",
      "type": "potion",
      "enabled": true,
      "metadata": {"season": "2025", "tier": "common"},
      "string_properties": {"school": "combat", "rarity": "common"},
      "numeric_properties": {"base_value": 50, "toxicity_level": 20}
    },
    ...
  ]
}
```

**Key Point**: All items for a catalog are stored in one JSONB array in a single row.

## Three PostgreSQL Indexes

### 1. BTree Index (`idx_storage_catalog_alchemy`)
**What it does**: Quickly finds catalog rows by collection and key pattern

**How it works**: Like an index in a book - directly jumps to relevant pages
```
collection = 'catalogs' AND key LIKE 'catalog_%_alchemy'
```

**Used for**: Finding which catalogs exist, filtering by catalog_id

### 2. GIN Index (`idx_storage_item_id`)
**What it does**: Quickly finds rows containing specific item_ids in JSON

**How it works**: Creates an index of all JSONB keys and values
```
value::jsonb @> '{"items": [{"item_id": "SWALLOW"}]}'
```

**Used for**: Searching by item_id (uses JSONB containment operator `@>`)

### 3. GIN Index (`idx_storage_value_gin`)
**What it does**: Indexes all JSONB content for general queries

**How it works**: Indexes everything inside the JSON, making all JSON queries fast

**Used for**: All JSONB path queries (item properties, metadata, etc.)

## How Search Works - Step by Step

### Example: Search for potions in a catalog

**Request**:
```json
{
  "catalog_id": "test",
  "type": "potion",
  "limit": 10
}
```

### Step 1: Filter Storage Rows (Uses BTree Index)

```sql
FROM storage s
WHERE s.collection = 'catalogs' 
  AND s.key LIKE 'catalog_%_alchemy'
  AND s.key = 'catalog_test_alchemy'
```

**What happens**: PostgreSQL uses `idx_storage_catalog_alchemy` to quickly find the catalog row. No table scan needed.

### Step 2: Expand Items Array (LATERAL Join)

```sql
LATERAL jsonb_array_elements(s.value::jsonb->'items') AS item
```

**What happens**: Takes the JSON array `{"items": [...]}` and creates one row per item:
- Before: 1 row with array of 10 items
- After: 10 rows, each with one item

**Example transformation**:
```
Input row:  {items: [item1, item2, item3]}
Output rows: item1
             item2
             item3
```

### Step 3: Filter Individual Items (Uses GIN Indexes)

```sql
WHERE item->>'type' = 'potion'
```

**What happens**: 
- PostgreSQL filters each expanded item
- Uses GIN indexes to quickly check JSONB properties
- Only returns items matching the filter

### Step 4: Apply Limit & Return

```sql
LIMIT 10
```

**What happens**: PostgreSQL only returns the first 10 matching items, not all items.

## Complete Query Example

```sql
SELECT item::text
FROM storage s,
LATERAL jsonb_array_elements(s.value::jsonb->'items') AS item
WHERE s.collection = 'catalogs'
  AND s.key LIKE 'catalog_%_alchemy'
  AND s.key = 'catalog_test_alchemy'  -- BTree index used here
  AND item->>'type' = 'potion'        -- GIN index used here
LIMIT 10
```

**What indexes are used**:
1. **BTree index** (`idx_storage_catalog_alchemy`): Finds the catalog row instantly
2. **GIN index** (`idx_storage_value_gin`): Quickly checks JSONB properties

## Filter Types & How They Work

### 1. Item ID Filter
```go
value::jsonb @> '{"items": [{"item_id": "SWALLOW"}]}'
```
- Uses **GIN index** (`idx_storage_item_id`)
- JSONB containment operator (`@>`) checks if JSON contains the structure
- Very fast - finds the exact row immediately

### 2. Simple Properties (type, enabled, linker)
```sql
item->>'type' = 'potion'
(item->>'enabled')::boolean = true
```
- Uses **GIN index** (`idx_storage_value_gin`)
- `->>` extracts text value from JSONB
- PostgreSQL indexes these for fast lookups

### 3. Nested Properties (metadata, string_properties)
```sql
item->'metadata'->>'season' = '2025'
item->'string_properties'->>'school' = 'combat'
```
- Uses **GIN index** (`idx_storage_value_gin`)
- `->` gets nested object, `->>` extracts value
- Index covers all nested paths

### 4. Numeric Ranges
```sql
(item->'numeric_properties'->>'base_value')::numeric >= 50
(item->'numeric_properties'->>'base_value')::numeric <= 100
```
- Uses **GIN index** (`idx_storage_value_gin`)
- Casts JSONB text to numeric for comparison
- Index supports range queries efficiently

## Why This Is Fast

### Without Indexes ❌
- **Full table scan**: Reads every row in storage table
- **Parse all JSON**: Must parse JSON in every row to check items
- **Application filtering**: Fetch all data, filter in Go code
- **Time**: O(n) - gets slower as data grows

### With Indexes ✅
- **Index lookup**: Directly finds relevant rows using BTree index
- **Indexed JSONB**: GIN indexes know where values are, no full parsing
- **Database filtering**: All filtering in PostgreSQL, optimized by query planner
- **Time**: O(log n) - stays fast as data grows

## Real Example from Tests

### Test: Find potions in catalog

**Setup**: Catalog has 3 items:
- Item 1: type="potion", school="combat"
- Item 2: type="potion", school="signs"
- Item 3: type="ingredient", school="general"

**Search**: `{"type": "potion"}`

**What happens**:
1. BTree index finds catalog row instantly
2. LATERAL expands items array: 3 rows
3. GIN index filters: `item->>'type' = 'potion'`
4. Returns 2 rows (items 1 and 2)
5. Handler paginates and returns to user

**Result**: 2 potions found, 0 ingredients (correctly filtered)

## Key Benefits

1. **All filtering in database**: No application-level loops or filtering
2. **Uses indexes**: Every query leverages appropriate indexes
3. **Scalable**: Performance stays good even with thousands of items
4. **Correct pagination**: LIMIT/OFFSET applied at database level
5. **Type-safe**: PostgreSQL validates JSONB structure

## Code Flow

```
1. Handler receives search request
   ↓
2. Service builds SQL query with filters
   ↓
3. PostgreSQL uses indexes to find rows
   ↓
4. PostgreSQL expands JSONB array
   ↓
5. PostgreSQL filters items using GIN indexes
   ↓
6. PostgreSQL applies LIMIT/OFFSET
   ↓
7. Results returned to application
   ↓
8. Application unmarshals JSON and returns
```

## Summary

- **Indexes do the heavy lifting**: BTree for rows, GIN for JSONB
- **No application filtering**: Everything in SQL
- **Fast and scalable**: Index lookups are O(log n)
- **Correct results**: Database ensures accuracy
- **Simple code**: Build SQL query, execute, return results

The magic is in PostgreSQL's index types:
- **BTree**: Fast row lookups
- **GIN**: Fast JSONB content searches

We just tell PostgreSQL what to find, and it uses indexes to find it quickly!

