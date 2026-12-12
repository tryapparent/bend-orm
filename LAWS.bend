import Base
import ./compiler/ast.bend as Ast
import ./compiler/compile.bend as Compile
import ./orm.bend as Orm

# State invariant: the next 1-based SQLite parameter index (?1, ?2, ...)
# is always 1 + length(accumulated_params).
def st_wf(st: Compile.St) -> Type:
  match st:
    case Compile.St{next, rev}:
      {next == Succ{List.length(&2, Ast.Val, rev)} : Nat}

law init_wf:
  st_wf(Compile.st_init())

law push_preserves_wf:
  for +st: Compile.St
  for +v: Ast.Val
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.st_push(st, v)))

law push_val_preserves_wf:
  for +st: Compile.St
  for +v: Ast.Val
  for h: st_wf(st)
  st_wf(Compile.st_push_val(st, v))

law append_params_preserves_wf:
  for +vals: List<&2, Ast.Val>
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.st_append_params(vals, st))

law out_wrap_preserves_wf:
  for +o: Compile.Out
  for +pre: String
  for +post: String
  for h: st_wf(Compile.out_st(o))
  st_wf(Compile.out_st(Compile.out_wrap(o, pre, post)))

law out_bind_preserves_wf:
  for +o: Compile.Out
  for -f: String -> Compile.St -> Compile.Out
  for ho: st_wf(Compile.out_st(o))
  for hf: @+s: String -> @+st: Compile.St -> st_wf(st) -> st_wf(Compile.out_st(f(s, st)))
  st_wf(Compile.out_st(Compile.out_bind(o, f)))

law vals_preserves_wf:
  for +vals: List<&2, Ast.Val>
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_vals(vals, st)))

law in_vals_preserves_wf:
  for +neg: Bool
  for +lhs: String
  for +vals: List<&2, Ast.Val>
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_in_vals(neg, lhs, vals, st)))

# Universal parameter-count conservation over EVERY scalar/aggregate Expr.
law expr_preserves_wf:
  for +e: Ast.Expr
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_expr(e, st)))

law maybe_expr_preserves_wf:
  for +pre: String
  for +m: Maybe<&2, Ast.Expr>
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_maybe_expr(pre, m, st)))

law exprs_preserves_wf:
  for +xs: List<&2, Ast.Expr>
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_exprs(xs, st)))

law joins_preserves_wf:
  for +js: List<&2, Ast.Join>
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_joins(js, st)))

law select_items_preserves_wf:
  for +xs: List<&2, Ast.SelectItem>
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_select_items(xs, st)))

law subquery_preserves_wf:
  for +sq: Ast.SubQuery
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_subquery(sq, st)))

law pred_preserves_wf:
  for +p: Ast.Pred
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_pred(p, st)))

law maybe_pred_preserves_wf:
  for +pre: String
  for +mp: Maybe<&2, Ast.Pred>
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_maybe_pred(pre, mp, st)))

law select_preserves_wf:
  for +sq: Ast.SelectQuery
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_select(sq, st)))

law assigns_preserves_wf:
  for +xs: List<&2, Ast.Assign>
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_assigns(xs, st)))

law insert_source_preserves_wf:
  for +src: Ast.InsertSource
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_insert_source(src, st)))

law conflict_preserves_wf:
  for +c: Ast.Conflict
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_conflict(c, st)))

# Universal parameter-count conservation over EVERY Query (SELECT, INSERT, UPDATE, DELETE, RAW).
law query_preserves_wf:
  for +q: Ast.Query
  for +st: Compile.St
  for h: st_wf(st)
  st_wf(Compile.out_st(Compile.compile_query_st(q, st)))

# Batch compilation preserves exact statement count.
law compile_all_length:
  for +qs: List<&2, Ast.Query>
  {List.length(&2, Ast.SqlStmt, Compile.compile_all(qs)) == List.length(&2, Ast.Query, qs) : Nat}

# Quoting safety laws: identifiers are always double-quoted, literals single-quoted.
law quote_ident_prefixed:
  for +name: String
  {String.starts_with(Compile.quote_ident(name), "\"") == True{} : Bool}

law quote_lit_prefixed:
  for +s: String
  {String.starts_with(Compile.quote_lit(s), "'") == True{} : Bool}

# Parameter isolation: adversarial SQL text passed as a param never enters SQL.
law injection_isolated_in_param:
  {Compile.compile(Orm.with_where(Orm.select("users", ["id"]), Orm.col_eq_text("name", "'; DROP TABLE users; --")))
    == Ast.SqlStmt{"SELECT \"id\" FROM \"users\" WHERE (\"name\" = ?1)", [Ast.VText{"'; DROP TABLE users; --"}]}
    : Ast.SqlStmt}

# Identifier quoting doubles embedded double quotes.
law ident_doubles_quotes:
  {Compile.quote_ident("a\"b") == "\"a\"\"b\"" : String}

# Empty IN list compiles safely to (0 = 1) with zero params (never invalid SQL IN ()).
law empty_in_is_false:
  {Compile.compile(Orm.with_where(Orm.select("users", ["id"]), Orm.in_texts(Orm.col("id"), Nil{})))
    == Ast.SqlStmt{"SELECT \"id\" FROM \"users\" WHERE (0 = 1)", Nil{}}
    : Ast.SqlStmt}
