; extends

;; Lower the priority of Rust string literals so injected languages (like SQL) take precedence
(
  [
    (raw_string_literal)
    (string_literal)
  ] @string
  (#set! priority 99)
)
