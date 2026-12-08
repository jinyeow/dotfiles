; nvim-treesitter-context query for PowerShell: the plugin ships none. Neovim finds this
; file on the runtimepath (the config directory) as the `context` query for powershell.
; Grammar: airbus-cert/tree-sitter-powershell, the parser nvim-treesitter installs.
; Function, class and method headers end at their opening brace.
(function_statement
  "{" @context.final) @context

(class_statement
  "{" @context.final) @context

(class_method_definition
  "{" @context.final) @context

(enum_statement
  "{" @context.final) @context

(if_statement
  (statement_block) @context.end) @context

(elseif_clause
  (statement_block) @context.end) @context

(else_clause
  (statement_block) @context.end) @context

(foreach_statement
  (statement_block) @context.end) @context

(for_statement
  (statement_block) @context.end) @context

(while_statement
  (statement_block) @context.end) @context

(do_statement
  (statement_block) @context.end) @context

(try_statement
  (statement_block) @context.end) @context

(catch_clause
  (statement_block) @context.end) @context

(finally_clause
  (statement_block) @context.end) @context

(switch_statement
  (switch_body) @context.end) @context

(switch_clause
  (statement_block) @context.end) @context
