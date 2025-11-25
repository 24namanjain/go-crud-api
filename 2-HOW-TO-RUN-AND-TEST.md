# How to Run and Test

## Quick Start

### 1. Build and Start Services

```bash
make build-and-up
```

This will:
- Build the Go module plugin
- Start PostgreSQL database
- Start Nakama server
- Create database indexes automatically

### 2. Prepare Test Data (Optional)

Test data is automatically prepared before running tests, but you can also prepare it manually:

```bash
make prepare-data
# or
./test/prepare-test-data.sh
```

This creates 125+ random alchemy items across multiple catalogs for comprehensive testing.

### 3. Run Tests

**All tests:**
```bash
make test
# or
./test/run-tests.sh 7
```

**Note:** Test data is automatically prepared before tests run.

**Specific tests:**
```bash
make test-crud      # CRUD operations only
make test-search   # Search operations only
make test-indexes  # Index tests only
```

**Interactive menu:**
```bash
./test/run-tests.sh
```

**Custom combination:**
```bash
./test/run-tests.sh 1,2,3  # Run tests 1, 2, and 3
```

## Available Tests

1. **CRUD Operations** - Create, Read, Update, Delete
2. **Search Operations** - Search with GIN index usage
3. **Index Creation** - Verify indexes exist
4. **Index Usage** - Verify indexes are used
5. **Index Statistics** - Show usage stats
6. **List Catalogs** - Test catalog listing

## Makefile Commands

```bash
make help          # Show all commands
make build         # Build the Go module
make up            # Start services
make down          # Stop services
make restart       # Restart all services
make test          # Run all tests (auto-prepares data)
make prepare-data  # Prepare test data manually
make test-crud     # Run CRUD tests only
make test-search   # Run search tests only
make test-indexes  # Run index tests only
make logs          # View Nakama logs
make status        # Check service status
```

## API Endpoints

All endpoints are RPC calls via Nakama's HTTP API at `http://localhost:7350/v2/rpc/`

- `create_alchemy_item` - Add new item
- `get_alchemy_items` - Get all items for catalog
- `get_alchemy_item` - Get single item
- `update_alchemy_item` - Update item
- `delete_alchemy_item` - Delete item
- `list_catalogs` - List all catalogs
- `search_alchemy_items` - Search with filters

## Example API Call

```bash
# Authenticate
TOKEN=$(curl -s -X POST "http://localhost:7350/v2/account/authenticate/custom" \
  -H "Authorization: Basic $(echo -n 'defaultkey:' | base64)" \
  -H "Content-Type: application/json" \
  -d '{"id":"test-user","create":true}' | grep -o '"token":"[^"]*' | cut -d'"' -f4)

# Create item
curl -X POST "http://localhost:7350/v2/rpc/create_alchemy_item?unwrap" \
  -H "Authorization: Bearer ${TOKEN}" \
  -H "Content-Type: application/json" \
  -d '{
    "catalog_id": "test-catalog",
    "item_id": "SWALLOW",
    "name": "Swallow Potion",
    "type": "potion",
    "enabled": true
  }'
```

## Service Ports

- **Nakama API**: http://localhost:7350
- **Nakama Console**: http://localhost:7351 (admin/nakama123)
- **PostgreSQL**: localhost:5433

## Troubleshooting

**Services not running:**
```bash
make up
docker compose ps
```

**Check logs:**
```bash
make logs
docker compose logs postgres
```

**Rebuild:**
```bash
make restart
```

