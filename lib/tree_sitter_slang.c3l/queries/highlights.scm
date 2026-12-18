; inherits: c

(call_expression
  function: (qualified_identifier
    name: (identifier) @function))

(template_function
  name: (identifier) @function)

(template_method
  name: (field_identifier) @function)

(function_declarator
  declarator: (qualified_identifier
    name: (identifier) @function))

(function_declarator
  declarator: (field_identifier) @function)

((namespace_identifier) @type
 (#match? @type "^[A-Z]"))

(this) @variable.builtin

(null "nullptr" @constant)

(raw_string_literal) @string

(hlsl_attribute) @attribute

(semantics (identifier) @attribute)

(qualifiers) @type.qualifier

[
  "catch"
  "class"
  "co_await"
  "co_return"
  "co_yield"
  "constexpr"
  "constinit"
  "consteval"
  "delete"
  "explicit"
  "extension"
  "final"
  "friend"
  "interface"
  "let"
  "mutable"
  "namespace"
  "noexcept"
  "new"
  "override"
  "private"
  "protected"
  "public"
  "template"
  "throw"
  "try"
  "typename"
  "using"
  "concept"
  "requires"
  "virtual"
  "var"
  "This"
  "dyn"
  "some"
  "where"
  "associatedtype"
  "__init"
  "__subscript"
  "__exported"
  "discard"
  "cbuffer"
] @keyword
