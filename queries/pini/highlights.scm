; Pini reference 高亮查询：关键字、类型、函数、字段、字面量、注释与运算符。
[
  "var" "let" "func" "enum" "object"
  "if" "elif" "else" "match" "case"
  "while" "step" "for" "in"
  "try" "return" "break" "continue"
  "self" "own" "defer" "import" "export"
  "capture" "await" "wait" "unsafe" "test"
  "foreign" "detach" "using" "given" "unroll"
  "weak" "as" "struct" "trait" "impl"
] @keyword

(boolean_literal) @constant.builtin
(nil_literal) @constant.builtin
(pass_statement) @keyword
(self_expression) @variable.builtin

; 注释与文档注释
(comment) @comment
((comment) @comment.documentation
  (#match? @comment.documentation "^#"))

; 字面量
(string) @string
(interpolation) @string.interpolation
(integer_literal) @number
(float_literal) @number.float

; 类型
(type_identifier) @type
(embedded_field) @type
(block_name) @type
(struct_declaration name: [(identifier) (escaped_identifier)] @type)
(object_declaration name: [(identifier) (escaped_identifier)] @type)
(enum_declaration name: [(identifier) (escaped_identifier)] @type)
(trait_declaration name: [(identifier) (escaped_identifier)] @type)
(impl_block name: [(identifier) (escaped_identifier)] @type)
(impl_trait_list [(identifier) (escaped_identifier)] @type)
(impl_constraint name: [(identifier) (escaped_identifier)] @type)

; 函数与调用
(function_declaration name: [(identifier) (escaped_identifier)] @function)
(method_declaration name: [(identifier) (escaped_identifier)] @function.method)
(call_expression function: [(identifier) (escaped_identifier)] @function.call)
(call_expression function: (member_expression property: [(identifier) (escaped_identifier)] @function.call))
(generic_expression name: [(identifier) (escaped_identifier)] @function.call)

; @ 内建与类型值
(at_builtin "@" @punctuation.special)
(at_builtin name: [(identifier) (escaped_identifier)] @function.builtin)
((type_identifier) @type.builtin
  (#eq? @type.builtin "Type"))

; 字段、参数、变量与绑定
(field_declaration name: [(identifier) (escaped_identifier)] @property)
(member_expression property: [(identifier) (escaped_identifier)] @property)
(parameter name: [(identifier) (escaped_identifier)] @variable.parameter)
(variable_declaration pattern: [(identifier) (escaped_identifier)] @variable)
(pattern_binding name: [(identifier) (escaped_identifier)] @variable)
(pattern_binding label: [(identifier) (escaped_identifier)] @property)
(capture_statement name: [(identifier) (escaped_identifier)] @variable)

; 枚举项
(variant_declaration name: [(identifier) (escaped_identifier)] @constant)
(enum_case name: [(identifier) (escaped_identifier)] @constant)

; 运算符与标点
[
  "+" "-" "*" "/" "%" "++" "--"
  "+=" "-=" "*=" "/=" "%="
  "&&" "||" "!"
  "==" "!=" "<" ">" "<=" ">="
  "&" "|" "::" "^" "~" "<<" ">>"
  "&=" "|=" "^=" "<<=" ">>="
  "=" "->" "=>"
] @operator

["(" ")" "[" "]" "{" "}"] @punctuation.bracket
[":" "," "."] @punctuation.delimiter
