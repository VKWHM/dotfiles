; extends

;; =============================================================================
;; SQLx macro: query!, query_scalar!, and _unchecked variants (scoped)
;; The SQL query string is the first argument after '(', '{', or '['.
;; =============================================================================
(macro_invocation
  macro: (scoped_identifier
    path: (identifier) @_path
    name: (identifier) @_name)
  (token_tree
    [
      "("
      "{"
      "["
    ] .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#eq? @_path "sqlx")
  (#match? @_name "^query(_scalar)?(_unchecked)?$")
  (#set! injection.language "sql"))

;; =============================================================================
;; SQLx macro: query!, query_scalar!, and _unchecked variants (unscoped)
;; =============================================================================
(macro_invocation
  macro: (identifier) @_name
  (token_tree
    [
      "("
      "{"
      "["
    ] .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#match? @_name "^query(_scalar)?(_unchecked)?$")
  (#set! injection.language "sql"))

;; =============================================================================
;; SQLx macro: query_as! and query_as_unchecked! with raw_string_literal
;; Matches raw string literals anywhere in the token tree (typical for SQLx queries)
;; =============================================================================
(macro_invocation
  macro: (scoped_identifier
    path: (identifier) @_path
    name: (identifier) @_name)
  (token_tree
    (raw_string_literal (string_content) @injection.content))
  (#eq? @_path "sqlx")
  (#match? @_name "^query_as(_unchecked)?$")
  (#set! injection.language "sql"))

(macro_invocation
  macro: (identifier) @_name
  (token_tree
    (raw_string_literal (string_content) @injection.content))
  (#match? @_name "^query_as(_unchecked)?$")
  (#set! injection.language "sql"))

;; =============================================================================
;; SQLx macro: query_as! and query_as_unchecked! with standard string_literal
;; Matches the SQL string literal immediately following the target type parameter
;; =============================================================================
(macro_invocation
  macro: (scoped_identifier
    path: (identifier) @_path
    name: (identifier) @_name)
  (token_tree
    [
      "("
      "{"
      "["
    ] .
    (_) .
    "," .
    (string_literal (string_content) @injection.content))
  (#eq? @_path "sqlx")
  (#match? @_name "^query_as(_unchecked)?$")
  (#set! injection.language "sql"))

(macro_invocation
  macro: (identifier) @_name
  (token_tree
    [
      "("
      "{"
      "["
    ] .
    (_) .
    "," .
    (string_literal (string_content) @injection.content))
  (#match? @_name "^query_as(_unchecked)?$")
  (#set! injection.language "sql"))

(macro_invocation
  macro: (scoped_identifier
    path: (identifier) @_path
    name: (identifier) @_name)
  (token_tree
    [
      "("
      "{"
      "["
    ] .
    (_) .
    "::" .
    (_) .
    "," .
    (string_literal (string_content) @injection.content))
  (#eq? @_path "sqlx")
  (#match? @_name "^query_as(_unchecked)?$")
  (#set! injection.language "sql"))

(macro_invocation
  macro: (identifier) @_name
  (token_tree
    [
      "("
      "{"
      "["
    ] .
    (_) .
    "::" .
    (_) .
    "," .
    (string_literal (string_content) @injection.content))
  (#match? @_name "^query_as(_unchecked)?$")
  (#set! injection.language "sql"))

;; =============================================================================
;; SQLx functions: sqlx::query, query, query_as, query_scalar, raw_sql
;; =============================================================================
(call_expression
  function: (scoped_identifier
    path: (identifier) @_path
    name: (identifier) @_name)
  arguments: (arguments
    .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#eq? @_path "sqlx")
  (#match? @_name "^(query|query_as|query_scalar|raw_sql)$")
  (#set! injection.language "sql"))

(call_expression
  function: (generic_function
    function: (scoped_identifier
      path: (identifier) @_path
      name: (identifier) @_name))
  arguments: (arguments
    .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#eq? @_path "sqlx")
  (#match? @_name "^(query|query_as|query_scalar|raw_sql)$")
  (#set! injection.language "sql"))

(call_expression
  function: (identifier) @_name
  arguments: (arguments
    .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#match? @_name "^(query|query_as|query_scalar|raw_sql)$")
  (#set! injection.language "sql"))

(call_expression
  function: (generic_function
    function: (identifier) @_name)
  arguments: (arguments
    .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#match? @_name "^(query|query_as|query_scalar|raw_sql)$")
  (#set! injection.language "sql"))

;; =============================================================================
;; SQLx QueryBuilder: QueryBuilder::new(...) or sqlx::QueryBuilder::new(...)
;; =============================================================================
(call_expression
  function: (scoped_identifier
    path: (identifier) @_path
    name: (identifier) @_name)
  arguments: (arguments
    .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#eq? @_path "QueryBuilder")
  (#eq? @_name "new")
  (#set! injection.language "sql"))

(call_expression
  function: (scoped_identifier
    path: (scoped_identifier
      path: (identifier) @_sqlx
      name: (identifier) @_qb)
    name: (identifier) @_name)
  arguments: (arguments
    .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#eq? @_sqlx "sqlx")
  (#eq? @_qb "QueryBuilder")
  (#eq? @_name "new")
  (#set! injection.language "sql"))

(call_expression
  function: (scoped_identifier
    path: (generic_type
      type: (type_identifier) @_type)
    name: (identifier) @_name)
  arguments: (arguments
    .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#eq? @_type "QueryBuilder")
  (#eq? @_name "new")
  (#set! injection.language "sql"))

(call_expression
  function: (scoped_identifier
    path: (generic_type
      type: (scoped_identifier
        path: (identifier) @_sqlx
        name: (identifier) @_qb))
    name: (identifier) @_name)
  arguments: (arguments
    .
    [
      (string_literal (string_content) @injection.content)
      (raw_string_literal (string_content) @injection.content)
    ])
  (#eq? @_sqlx "sqlx")
  (#eq? @_qb "QueryBuilder")
  (#eq? @_name "new")
  (#set! injection.language "sql"))
