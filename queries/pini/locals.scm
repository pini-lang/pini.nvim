; 局部作用域：函数、方法、匿名函数与块作用域，以及定义与引用捕获。
[
  (function_declaration)
  (method_declaration)
  (lambda_expression)
  (block)
] @local.scope

(parameter name: [(identifier) (escaped_identifier)] @local.definition.parameter)
(variable_declaration pattern: [(identifier) (escaped_identifier)] @local.definition.var)
(for_statement pattern: [(identifier) (escaped_identifier)] @local.definition.var)
(pattern_binding name: [(identifier) (escaped_identifier)] @local.definition.var)
(capture_statement name: [(identifier) (escaped_identifier)] @local.definition.var)
(function_declaration name: [(identifier) (escaped_identifier)] @local.definition.function)
(method_declaration name: [(identifier) (escaped_identifier)] @local.definition.method)

[(identifier) (escaped_identifier)] @local.reference
