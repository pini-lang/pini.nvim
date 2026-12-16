; 缩进区域：块、声明块与控制流节点开始缩进，块尾与跳转语句收束。
[
  (block)
  (struct_declaration)
  (object_declaration)
  (enum_declaration)
  (trait_declaration)
  (impl_block)
  (given_block)
  (function_declaration)
  (method_declaration)
  (lambda_expression)
  (if_statement)
  (while_statement)
  (for_statement)
  (match_statement)
  (case_clause)
  (unroll_statement)
  (defer_statement)
] @indent.begin

(block) @indent.end

[
  (break_statement)
  (continue_statement)
  (return_statement)
] @indent.dedent
