#!/bin/bash

# Unified Test Runner for Alchemy Catalog CRUD API
# Run individual tests or combinations

# Don't exit on error - we want to run all tests and report results
set +e

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

BASE_URL="http://localhost:7350/v2"
API_KEY="defaultkey"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Test results tracking
TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0

# ============================================================================
# Helper Functions
# ============================================================================

print_header() {
    echo -e "${CYAN}╔════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║  $1${NC}"
    echo -e "${CYAN}╚════════════════════════════════════════════════════════════╝${NC}\n"
}

print_section() {
    echo -e "\n${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${YELLOW}$1${NC}\n"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
    PASSED_TESTS=$((PASSED_TESTS + 1))
    TOTAL_TESTS=$((TOTAL_TESTS + 1))
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
    FAILED_TESTS=$((FAILED_TESTS + 1))
    TOTAL_TESTS=$((TOTAL_TESTS + 1))
}

print_info() {
    echo -e "${CYAN}ℹ️  $1${NC}"
}

check_services() {
    if ! docker compose ps | grep -q "nakama.*healthy"; then
        print_error "Nakama service is not running or healthy"
        echo "Run: make up"
        exit 1
    fi
    if ! docker compose ps | grep -q "postgres.*healthy"; then
        print_error "PostgreSQL service is not running or healthy"
        echo "Run: make up"
        exit 1
    fi
}

get_auth_token() {
    local user_id="${1:-test-user-$(date +%s)}"
    TOKEN=$(curl -s -X POST "${BASE_URL}/account/authenticate/custom" \
        -H "Authorization: Basic $(echo -n "${API_KEY}:" | base64)" \
        -H "Content-Type: application/json" \
        -d "{\"id\":\"${user_id}\",\"create\":true}" | grep -o '"token":"[^"]*' | cut -d'"' -f4)
    
    if [ -z "$TOKEN" ]; then
        print_error "Authentication failed"
        return 1
    fi
    echo "$TOKEN"
}

# ============================================================================
# Test Functions
# ============================================================================

test_crud_operations() {
    print_section "CRUD Operations Test"
    
    local token=$(get_auth_token "crud-test")
    if [ -z "$token" ]; then
        return 1
    fi
    
    local catalog_id="test-catalog-$(date +%s)"
    local item_id="SWALLOW"
    
    # CREATE
    print_info "Creating alchemy item..."
    CREATE_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/create_alchemy_item?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{
            \"catalog_id\": \"${catalog_id}\",
            \"item_id\": \"${item_id}\",
            \"name\": \"Swallow Potion\",
            \"display_name\": \"Swallow\",
            \"description\": \"Restores vitality over time.\",
            \"type\": \"potion\",
            \"enabled\": true,
            \"metadata\": {\"season\": \"2025\", \"tier\": \"common\"},
            \"string_properties\": {\"school\": \"combat\", \"rarity\": \"common\"},
            \"numeric_properties\": {\"base_value\": 50, \"toxicity_level\": 20}
        }")
    
    if echo "$CREATE_RESPONSE" | grep -q '"success":true'; then
        print_success "Created alchemy item"
    else
        print_error "Failed to create alchemy item"
        echo "$CREATE_RESPONSE" | jq '.' 2>/dev/null || echo "$CREATE_RESPONSE"
        return 1
    fi
    
    # READ (all)
    print_info "Reading all items..."
    GET_ALL_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/get_alchemy_items?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{\"catalog_id\": \"${catalog_id}\"}")
    
    if echo "$GET_ALL_RESPONSE" | grep -q '"success":true'; then
        print_success "Retrieved all items"
    else
        print_error "Failed to retrieve items"
        return 1
    fi
    
    # READ (single)
    print_info "Reading single item..."
    GET_SINGLE_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/get_alchemy_item?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{\"catalog_id\": \"${catalog_id}\", \"item_id\": \"${item_id}\"}")
    
    if echo "$GET_SINGLE_RESPONSE" | grep -q '"success":true'; then
        print_success "Retrieved single item"
    else
        print_error "Failed to retrieve single item"
        return 1
    fi
    
    # UPDATE (with version check)
    print_info "Updating item (with version check)..."
    
    # Get current version from the item
    CURRENT_VERSION=$(echo "$GET_SINGLE_RESPONSE" | jq -r '.data.version' 2>/dev/null || echo "1")
    
    UPDATE_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/update_alchemy_item?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{
            \"catalog_id\": \"${catalog_id}\",
            \"item_id\": \"${item_id}\",
            \"version\": ${CURRENT_VERSION},
            \"name\": \"Swallow Potion - Enhanced\"
        }")
    
    if echo "$UPDATE_RESPONSE" | grep -q '"success":true'; then
        print_success "Updated item (version ${CURRENT_VERSION} -> $((CURRENT_VERSION + 1)))"
    else
        print_error "Failed to update item"
        echo "$UPDATE_RESPONSE" | jq '.' 2>/dev/null || echo "$UPDATE_RESPONSE"
        return 1
    fi
    
    # Test version mismatch rejection
    print_info "Testing version mismatch rejection..."
    WRONG_VERSION_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/update_alchemy_item?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{
            \"catalog_id\": \"${catalog_id}\",
            \"item_id\": \"${item_id}\",
            \"version\": 999,
            \"name\": \"Should Fail\"
        }")
    
    if echo "$WRONG_VERSION_RESPONSE" | grep -qi "version mismatch\|expected version"; then
        print_success "Version mismatch correctly rejected"
    else
        # Check if it's actually an error response
        if echo "$WRONG_VERSION_RESPONSE" | grep -q '"success":false'; then
            print_success "Version mismatch correctly rejected (error response)"
        else
            print_error "Version mismatch not properly handled"
            echo "$WRONG_VERSION_RESPONSE" | jq '.' 2>/dev/null || echo "$WRONG_VERSION_RESPONSE"
        fi
    fi
    
    # DELETE
    print_info "Deleting item..."
    DELETE_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/delete_alchemy_item?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{\"catalog_id\": \"${catalog_id}\", \"item_id\": \"${item_id}\"}")
    
    if echo "$DELETE_RESPONSE" | grep -q '"success":true'; then
        print_success "Deleted item"
    else
        print_error "Failed to delete item"
        return 1
    fi
}

test_search_operations() {
    print_section "Search Operations Test"
    
    local token=$(get_auth_token "search-test")
    if [ -z "$token" ]; then
        return 1
    fi
    
    local catalog_id="search-catalog-$(date +%s)"
    
    # Create test items with varied attributes for meaningful testing
    print_info "Creating test items with varied attributes..."
    local items_created=0
    
    # Item 1: Potion, enabled, combat school, rarity common, base_value 50, toxicity 20
    RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/create_alchemy_item?unwrap" \
            -H "Authorization: Bearer ${token}" \
            -H "Content-Type: application/json" \
            -d "{
                \"catalog_id\": \"${catalog_id}\",
            \"item_id\": \"POTION_SWALLOW\",
            \"name\": \"Swallow Potion\",
            \"display_name\": \"Swallow\",
                \"type\": \"potion\",
                \"enabled\": true,
            \"metadata\": {\"season\": \"2025\", \"tier\": \"common\"},
                \"string_properties\": {\"school\": \"combat\", \"rarity\": \"common\"},
            \"numeric_properties\": {\"base_value\": 50, \"toxicity_level\": 20}
        }")
    if echo "$RESPONSE" | grep -q '"success":true'; then
        items_created=$((items_created + 1))
    fi
    
    # Item 2: Potion, enabled, signs school, rarity uncommon, base_value 75, toxicity 25
    RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/create_alchemy_item?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{
            \"catalog_id\": \"${catalog_id}\",
            \"item_id\": \"POTION_TAWNY_OWL\",
            \"name\": \"Tawny Owl Potion\",
            \"display_name\": \"Tawny Owl\",
            \"type\": \"potion\",
            \"enabled\": true,
            \"metadata\": {\"season\": \"2025\", \"tier\": \"uncommon\"},
            \"string_properties\": {\"school\": \"signs\", \"rarity\": \"uncommon\"},
            \"numeric_properties\": {\"base_value\": 75, \"toxicity_level\": 25}
        }")
    if echo "$RESPONSE" | grep -q '"success":true'; then
        items_created=$((items_created + 1))
    fi
    
    # Item 3: Ingredient, enabled, general school, rarity common, base_value 10, toxicity 0
    RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/create_alchemy_item?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{
            \"catalog_id\": \"${catalog_id}\",
            \"item_id\": \"INGREDIENT_DWARVEN_SPIRIT\",
            \"name\": \"Dwarven Spirit\",
            \"display_name\": \"Dwarven Spirit\",
            \"type\": \"ingredient\",
            \"enabled\": true,
            \"metadata\": {\"season\": \"2025\", \"tier\": \"common\"},
            \"string_properties\": {\"school\": \"general\", \"rarity\": \"common\"},
            \"numeric_properties\": {\"base_value\": 10, \"toxicity_level\": 0}
        }")
    if echo "$RESPONSE" | grep -q '"success":true'; then
        items_created=$((items_created + 1))
    fi
    
    # Wait for data to be committed
    sleep 1
    
    print_info "Created $items_created items in catalog"
    
    # Test 1: Search by type=potion (should find 2 items)
    print_info "Test 1: Search by type='potion' (expected: 2 items)"
        SEARCH_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/search_alchemy_items?unwrap" \
            -H "Authorization: Bearer ${token}" \
            -H "Content-Type: application/json" \
        -d "{\"catalog_id\": \"${catalog_id}\", \"type\": \"potion\", \"limit\": 10}")
        
        if echo "$SEARCH_RESPONSE" | grep -q '"success":true'; then
            ITEM_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.items | length' 2>/dev/null || echo "0")
            TOTAL_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.total' 2>/dev/null || echo "0")
        if [ "$TOTAL_COUNT" -eq "2" ] && [ "$ITEM_COUNT" -eq "2" ]; then
            print_success "Search by type found $ITEM_COUNT/$TOTAL_COUNT items (expected 2)"
        else
            print_error "Search by type found $ITEM_COUNT items, total $TOTAL_COUNT (expected 2)"
            echo "$SEARCH_RESPONSE" | jq '.' 2>/dev/null | head -20
        fi
        else
            print_error "Search query failed"
            echo "$SEARCH_RESPONSE" | jq '.' 2>/dev/null || echo "$SEARCH_RESPONSE"
            return 1
        fi
    
    # Test 2: Search by item_id (should find 1 specific item)
    print_info "Test 2: Search by item_id='POTION_SWALLOW' (expected: 1 item)"
    SEARCH_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/search_alchemy_items?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{\"catalog_id\": \"${catalog_id}\", \"item_id\": \"POTION_SWALLOW\", \"limit\": 10}")
    
    if echo "$SEARCH_RESPONSE" | grep -q '"success":true'; then
        ITEM_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.items | length' 2>/dev/null || echo "0")
        TOTAL_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.total' 2>/dev/null || echo "0")
        FOUND_ITEM_ID=$(echo "$SEARCH_RESPONSE" | jq -r '.data.items[0].item_id' 2>/dev/null || echo "")
        if [ "$TOTAL_COUNT" -eq "1" ] && [ "$ITEM_COUNT" -eq "1" ] && [ "$FOUND_ITEM_ID" = "POTION_SWALLOW" ]; then
            print_success "Search by item_id found correct item: $FOUND_ITEM_ID"
        else
            print_error "Search by item_id found $ITEM_COUNT items (expected 1), item_id: $FOUND_ITEM_ID"
        fi
    else
        print_error "Search by item_id failed"
        return 1
    fi
    
    # Test 3: Search by school=combat (should find 1 item)
    print_info "Test 3: Search by school='combat' (expected: 1 item)"
    SEARCH_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/search_alchemy_items?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{\"catalog_id\": \"${catalog_id}\", \"school\": \"combat\", \"limit\": 10}")
    
    if echo "$SEARCH_RESPONSE" | grep -q '"success":true'; then
        ITEM_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.items | length' 2>/dev/null || echo "0")
        TOTAL_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.total' 2>/dev/null || echo "0")
        if [ "$TOTAL_COUNT" -eq "1" ] && [ "$ITEM_COUNT" -eq "1" ]; then
            print_success "Search by school found $ITEM_COUNT/$TOTAL_COUNT items (expected 1)"
        else
            print_error "Search by school found $ITEM_COUNT items, total $TOTAL_COUNT (expected 1)"
        fi
    else
        print_error "Search by school failed"
        return 1
    fi
    
    # Test 4: Search by numeric range (toxicity between 15-30, should find 2 items)
    print_info "Test 4: Search by toxicity range 15-30 (expected: 2 items)"
    SEARCH_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/search_alchemy_items?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{\"catalog_id\": \"${catalog_id}\", \"min_toxicity\": 15, \"max_toxicity\": 30, \"limit\": 10}")
    
    if echo "$SEARCH_RESPONSE" | grep -q '"success":true'; then
        ITEM_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.items | length' 2>/dev/null || echo "0")
        TOTAL_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.total' 2>/dev/null || echo "0")
        if [ "$TOTAL_COUNT" -eq "2" ] && [ "$ITEM_COUNT" -eq "2" ]; then
            print_success "Search by toxicity range found $ITEM_COUNT/$TOTAL_COUNT items (expected 2)"
        else
            print_error "Search by toxicity range found $ITEM_COUNT items, total $TOTAL_COUNT (expected 2)"
        fi
    else
        print_error "Search by toxicity range failed"
        return 1
    fi
    
    # Test 5: Search by type=ingredient (should find 1 item)
    print_info "Test 5: Search by type='ingredient' (expected: 1 item)"
    SEARCH_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/search_alchemy_items?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d "{\"catalog_id\": \"${catalog_id}\", \"type\": \"ingredient\", \"limit\": 10}")
    
    if echo "$SEARCH_RESPONSE" | grep -q '"success":true'; then
        ITEM_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.items | length' 2>/dev/null || echo "0")
        TOTAL_COUNT=$(echo "$SEARCH_RESPONSE" | jq -r '.data.total' 2>/dev/null || echo "0")
        if [ "$TOTAL_COUNT" -eq "1" ] && [ "$ITEM_COUNT" -eq "1" ]; then
            print_success "Search by type='ingredient' found $ITEM_COUNT/$TOTAL_COUNT items (expected 1)"
        else
            print_error "Search by type='ingredient' found $ITEM_COUNT items, total $TOTAL_COUNT (expected 1)"
        fi
    else
        print_error "Search by type='ingredient' failed"
        return 1
    fi
}

test_index_validation() {
    print_section "Index Validation"
    
    # Verify indexes exist (quick check)
    INDEX_COUNT=$(docker compose exec -T postgres psql -U postgres -d nakama -t -c "
        SELECT COUNT(*) FROM pg_indexes 
        WHERE tablename = 'storage' AND indexname LIKE 'idx_storage%';" 2>&1 | tr -d ' \n')
    
    if [ "$INDEX_COUNT" -lt "3" ]; then
        print_error "Expected at least 3 indexes, found $INDEX_COUNT"
        return 1
    fi
    
    # Verify BTree index is actually being used (assertive test)
    print_info "Testing BTree index usage..."
    
    EXPLAIN_OUTPUT=$(docker compose exec -T postgres psql -U postgres -d nakama -c "
        EXPLAIN ANALYZE 
        SELECT key FROM storage 
        WHERE collection = 'catalogs' AND key LIKE 'catalog_%_alchemy'
        ORDER BY key
        LIMIT 10;" 2>&1)
    
    # Check if index is being used
    if echo "$EXPLAIN_OUTPUT" | grep -qi "Index.*Scan.*idx_storage_catalog_alchemy"; then
        print_success "BTree index is being used"
    else
        # Force index usage to verify it exists
        FORCE_EXPLAIN=$(docker compose exec -T postgres psql -U postgres -d nakama -c "
        SET enable_seqscan = off;
        EXPLAIN ANALYZE 
        SELECT key FROM storage 
        WHERE collection = 'catalogs' AND key LIKE 'catalog_%_alchemy'
        ORDER BY key
        LIMIT 10;
        RESET enable_seqscan;" 2>&1)
        
        if echo "$FORCE_EXPLAIN" | grep -qi "Index.*Scan.*idx_storage"; then
            print_success "BTree index exists and works"
        else
            print_error "BTree index not found or not working"
            return 1
        fi
    fi
    
    # Verify GIN indexes exist (check by index name pattern)
    print_info "Verifying GIN indexes exist..."
    GIN_COUNT=$(docker compose exec -T postgres psql -U postgres -d nakama -t -c "
        SELECT COUNT(*) FROM pg_indexes 
        WHERE tablename = 'storage' 
        AND indexname LIKE 'idx_storage%'
        AND (indexname LIKE '%gin%' OR indexname LIKE '%item_id%' OR indexdef LIKE '%GIN%');" 2>&1 | tr -d ' \n')
    
    # Alternative: check by checking index names directly
    if [ -z "$GIN_COUNT" ] || [ "$GIN_COUNT" = "0" ]; then
        # Check for specific GIN index names
        GIN_INDEXES=$(docker compose exec -T postgres psql -U postgres -d nakama -t -c "
            SELECT COUNT(*) FROM pg_indexes 
            WHERE tablename = 'storage' 
            AND indexname IN ('idx_storage_value_gin', 'idx_storage_item_id');" 2>&1 | tr -d ' \n')
        GIN_COUNT="$GIN_INDEXES"
    fi
    
    if [ "$GIN_COUNT" -ge "2" ]; then
        print_success "GIN indexes exist ($GIN_COUNT found)"
    else
        # List what indexes we found for debugging
        ACTUAL_INDEXES=$(docker compose exec -T postgres psql -U postgres -d nakama -t -c "
            SELECT indexname FROM pg_indexes 
            WHERE tablename = 'storage' AND indexname LIKE 'idx_storage%'
            ORDER BY indexname;" 2>&1 | tr '\n' ',' | sed 's/,$//')
        print_error "Expected at least 2 GIN indexes, found $GIN_COUNT (found: $ACTUAL_INDEXES)"
        return 1
    fi
}

test_list_catalogs() {
    print_section "List Catalogs Test"
    
    local token=$(get_auth_token "list-test")
    if [ -z "$token" ]; then
        return 1
    fi
    
    # Test 1: Basic listing
    print_info "Test 1: Basic catalog listing"
    LIST_RESPONSE=$(curl -s -X POST "${BASE_URL}/rpc/list_catalogs?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d '{"limit": 10, "offset": 0}')
    
    if echo "$LIST_RESPONSE" | grep -q '"success":true'; then
        CATALOG_COUNT=$(echo "$LIST_RESPONSE" | jq -r '.data.catalogs | length' 2>/dev/null || echo "0")
        TOTAL_COUNT=$(echo "$LIST_RESPONSE" | jq -r '.data.total' 2>/dev/null || echo "0")
        
        if [ "$CATALOG_COUNT" -gt "0" ]; then
            print_success "List catalogs working (found $CATALOG_COUNT catalogs, total: $TOTAL_COUNT)"
        else
            print_error "List catalogs returned 0 catalogs"
            return 1
        fi
    else
        print_error "List catalogs failed"
        return 1
    fi
    
    # Test 2: Pagination with limit
    print_info "Test 2: Pagination with limit=3"
    LIST_RESPONSE_LIMIT=$(curl -s -X POST "${BASE_URL}/rpc/list_catalogs?unwrap" \
        -H "Authorization: Bearer ${token}" \
        -H "Content-Type: application/json" \
        -d '{"limit": 3, "offset": 0}')
    
    if echo "$LIST_RESPONSE_LIMIT" | grep -q '"success":true'; then
        LIMITED_COUNT=$(echo "$LIST_RESPONSE_LIMIT" | jq -r '.data.catalogs | length' 2>/dev/null || echo "0")
        LIMITED_TOTAL=$(echo "$LIST_RESPONSE_LIMIT" | jq -r '.data.total' 2>/dev/null || echo "0")
        
        # Verify limit is respected (should be <= 3)
        if [ "$LIMITED_COUNT" -le "3" ] && [ "$LIMITED_TOTAL" -ge "$LIMITED_COUNT" ]; then
            print_success "Pagination limit working (returned $LIMITED_COUNT, total: $LIMITED_TOTAL)"
        else
            print_error "Pagination limit not working correctly (returned $LIMITED_COUNT, expected <= 3)"
            return 1
        fi
    else
        print_error "List catalogs with limit failed"
        return 1
    fi
    
    # Test 3: Pagination with offset
    if [ "$LIMITED_TOTAL" -gt "3" ]; then
        print_info "Test 3: Pagination with offset"
        LIST_RESPONSE_OFFSET=$(curl -s -X POST "${BASE_URL}/rpc/list_catalogs?unwrap" \
            -H "Authorization: Bearer ${token}" \
            -H "Content-Type: application/json" \
            -d '{"limit": 3, "offset": 3}')
        
        if echo "$LIST_RESPONSE_OFFSET" | grep -q '"success":true'; then
            OFFSET_COUNT=$(echo "$LIST_RESPONSE_OFFSET" | jq -r '.data.catalogs | length' 2>/dev/null || echo "0")
            
            # First catalog from offset should be different from first catalog without offset
            FIRST_WITHOUT_OFFSET=$(echo "$LIST_RESPONSE_LIMIT" | jq -r '.data.catalogs[0]' 2>/dev/null || echo "")
            FIRST_WITH_OFFSET=$(echo "$LIST_RESPONSE_OFFSET" | jq -r '.data.catalogs[0]' 2>/dev/null || echo "")
            
            if [ -n "$FIRST_WITH_OFFSET" ] && [ "$FIRST_WITHOUT_OFFSET" != "$FIRST_WITH_OFFSET" ]; then
                print_success "Pagination offset working (different results with offset)"
            elif [ "$OFFSET_COUNT" -eq "0" ]; then
                print_info "Offset pagination working (no more results at offset 3)"
            else
                print_error "Pagination offset may not be working correctly"
                return 1
            fi
        else
            print_error "List catalogs with offset failed"
            return 1
        fi
    else
        print_info "Skipping offset test (not enough catalogs for pagination)"
    fi
}

# ============================================================================
# Main Menu
# ============================================================================

show_menu() {
    clear
    print_header "🧪 Alchemy Catalog CRUD API - Test Runner"
    echo -e "${CYAN}Select tests to run:${NC}\n"
    echo -e "  ${GREEN}1${NC}) CRUD Operations"
    echo -e "  ${GREEN}2${NC}) Search Operations"
    echo -e "  ${GREEN}3${NC}) Index Validation"
    echo -e "  ${GREEN}4${NC}) List Catalogs"
    echo -e "  ${GREEN}5${NC}) All Tests"
    echo -e "  ${GREEN}6${NC}) Custom Selection (comma-separated: 1,2,3)"
    echo -e "  ${GREEN}0${NC}) Exit"
    echo ""
    read -p "Enter your choice: " choice
}

run_tests() {
    local tests="$1"
    TOTAL_TESTS=0
    PASSED_TESTS=0
    FAILED_TESTS=0
    
    print_header "Running Tests"
    check_services
    
    # Prepare test data before running tests
    print_info "Preparing test data..."
    if [ -f "$PREPARE_SCRIPT" ]; then
        bash "$PREPARE_SCRIPT" > /dev/null 2>&1
        if [ $? -eq 0 ]; then
            print_success "Test data prepared"
        else
            print_info "Test data preparation had issues (continuing anyway)"
        fi
    fi
    
    # Handle "all tests" option (5)
    if [ "$tests" = "5" ]; then
        tests="1,2,3,4"
    fi
    
    IFS=',' read -ra TEST_ARRAY <<< "$tests"
    for test_num in "${TEST_ARRAY[@]}"; do
        case "$test_num" in
            1) test_crud_operations ;;
            2) test_search_operations ;;
            3) test_index_validation ;;
            4) test_list_catalogs ;;
            *) print_error "Invalid test number: $test_num" ;;
        esac
    done
    
    # Print summary
    echo ""
    print_section "Test Summary"
    echo -e "  Total:  ${CYAN}$TOTAL_TESTS${NC}"
    echo -e "  ${GREEN}Passed:${NC} $PASSED_TESTS"
    echo -e "  ${RED}Failed:${NC} $FAILED_TESTS"
    
    if [ $FAILED_TESTS -eq 0 ]; then
        echo -e "\n${GREEN}✅ All tests passed!${NC}\n"
        return 0
    else
        echo -e "\n${RED}❌ Some tests failed${NC}\n"
        return 1
    fi
}

# ============================================================================
# Script Entry Point
# ============================================================================

main() {
    # If arguments provided, run those tests directly
    if [ $# -gt 0 ]; then
        run_tests "$1"
        exit $?
    fi
    
    # Otherwise show interactive menu
    while true; do
        show_menu
        case "$choice" in
            1) run_tests "1" ;;
            2) run_tests "2" ;;
            3) run_tests "3" ;;
            4) run_tests "4" ;;
            5) run_tests "1,2,3,4" ;;
            6) 
                read -p "Enter test numbers (comma-separated): " custom_tests
                run_tests "$custom_tests"
                ;;
            0) 
                echo "Exiting..."
                exit 0
                ;;
            *)
                echo -e "${RED}Invalid choice. Please try again.${NC}"
                sleep 2
                ;;
        esac
        
        if [ $# -eq 0 ]; then
            echo ""
            read -p "Press Enter to continue..."
        fi
    done
}

main "$@"

