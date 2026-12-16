; 折叠区域：声明块、函数体、控制流块、实现块与连续注释。
[
  (struct_declaration)
  (object_declaration)
  (enum_declaration)
  (trait_declaration)
  (impl_block)
  (given_block)
  (import_block)
  (export_block)
  (foreign_block)
  (function_declaration)
  (method_declaration)
  (lambda_expression)
  (block)
  (if_statement)
  (while_statement)
  (for_statement)
  (match_statement)
  (case_clause)
  (unroll_statement)
] @fold

((comment)+ @fold)
