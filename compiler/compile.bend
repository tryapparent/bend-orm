import Base
import ./ast.bend as Ast
import ./parallel.bend as Par

# Compiler state: next 1-based SQLite parameter index (?1, ?2, ...) and
# accumulated parameters in reverse order for O(1) push.
type St is Data:
  St{next: Nat, rev_params: List<&2, Ast.Val>}

type Out is Data:
  Out{sql: String, st: St}

def st_init() -> St:
  St{1n, Nil{}}

def st_push(st: St, val: Ast.Val) -> Out:
  match st:
    case St{+next, rev}:
      Out{"?" ++ Nat.show(next), St{Succ{next}, Con{val, rev}}}

def st_push_val(st: St, val: Ast.Val) -> St:
  match st:
    case St{next, rev}:
      St{Succ{next}, Con{val, rev}}

def st_append_params(vals: List<&2, Ast.Val>, st: St) -> St:
  match vals:
    case Nil{}: st
    case Con{v, rest}:
      st_append_params(rest, st_push_val(st, v))

def st_params(st: St) -> List<&2, Ast.Val>:
  match st:
    case St{_, rev}:
      List.reverse(&2, Ast.Val, rev)

def out_bind(o: Out, f: String -> St -> Out) -> Out:
  match o:
    case Out{s, st}:
      f(s, st)

def out_wrap(o: Out, pre: String, post: String) -> Out:
  match o:
    case Out{s, st}:
      Out{pre ++ s ++ post, st}

def out_st(o: Out) -> St:
  match o:
    case Out{_, st}: st

# Double-quote a SQLite identifier, doubling any embedded double-quote (").
def escape_ident_char(eq: Bool, ch: Char, tail: String) -> String:
  match eq:
    case True{}: "\"\"" ++ tail
    case False{}: SCon{ch, tail}

def escape_ident_chars(s: String) -> String:
  match s:
    case SNil{}: ""
    case SCon{+ch, rest}:
      escape_ident_char(Char.is_eq(ch, '"'), ch, escape_ident_chars(rest))

def quote_ident(name: String) -> String:
  "\"" ++ escape_ident_chars(name) ++ "\""

# Single-quote a SQLite string literal, doubling any embedded single-quote (').
def escape_lit_char(eq: Bool, ch: Char, tail: String) -> String:
  match eq:
    case True{}: "''" ++ tail
    case False{}: SCon{ch, tail}

def escape_lit_chars(s: String) -> String:
  match s:
    case SNil{}: ""
    case SCon{+ch, rest}:
      escape_lit_char(Char.is_eq(ch, '\''), ch, escape_lit_chars(rest))

def quote_lit(s: String) -> String:
  "'" ++ escape_lit_chars(s) ++ "'"

def render_signed_nat(neg: Bool, mag: Nat) -> String:
  match neg:
    case False{}: Nat.show(mag)
    case True{}:
      match mag:
        case 0n: "0"
        case Succ{p}: "-" ++ Nat.show(Succ{p})

def render_lit(lit: Ast.Lit) -> String:
  match lit:
    case Ast.LNull{}: "NULL"
    case Ast.LText{v}: quote_lit(v)
    case Ast.LNat{n}: Nat.show(n)
    case Ast.LInt{neg, mag}: render_signed_nat(neg, mag)

def render_lits(lits: List<&2, Ast.Lit>) -> List<&2, String>:
  match lits:
    case Nil{}: Nil{}
    case Con{l, rest}: Con{render_lit(l), render_lits(rest)}

def quote_idents(cols: List<&2, String>) -> List<&2, String>:
  match cols:
    case Nil{}: Nil{}
    case Con{c, rest}: Con{quote_ident(c), quote_idents(rest)}

def join_idents(cols: List<&2, String>) -> String:
  String.join(quote_idents(cols), ", ")

def join_pair(a: String, sep: String, b: String) -> String:
  match b:
    case SNil{}: a
    case SCon{ch, rest}: a ++ sep ++ SCon{ch, rest}

def render_op(op: Ast.BinOp) -> String:
  match op:
    case Ast.OpEq{}: " = "
    case Ast.OpNe{}: " <> "
    case Ast.OpLt{}: " < "
    case Ast.OpLe{}: " <= "
    case Ast.OpGt{}: " > "
    case Ast.OpGe{}: " >= "
    case Ast.OpAnd{}: " AND "
    case Ast.OpOr{}: " OR "
    case Ast.OpAdd{}: " + "
    case Ast.OpSub{}: " - "
    case Ast.OpLike{}: " LIKE "
    case Ast.OpGlob{}: " GLOB "
    case Ast.OpConcat{}: " || "

def render_cast_type(ct: Ast.CastType) -> String:
  match ct:
    case Ast.CastText{}: "TEXT"
    case Ast.CastInteger{}: "INTEGER"
    case Ast.CastReal{}: "REAL"
    case Ast.CastBlob{}: "BLOB"

def render_raise(act: Ast.RaiseAction) -> String:
  match act:
    case Ast.RaiseIgnore{}: "RAISE(IGNORE)"
    case Ast.RaiseRollback{msg}: "RAISE(ROLLBACK, " ++ quote_lit(msg) ++ ")"
    case Ast.RaiseAbort{msg}: "RAISE(ABORT, " ++ quote_lit(msg) ++ ")"
    case Ast.RaiseFail{msg}: "RAISE(FAIL, " ++ quote_lit(msg) ++ ")"

def render_group_clause(cols: List<&2, String>) -> String:
  match cols:
    case Nil{}: ""
    case Con{c, rest}: " GROUP BY " ++ join_idents(Con{c, rest})

def render_union_kw(all: Bool) -> String:
  match all:
    case True{}: " UNION ALL "
    case False{}: " UNION "

def render_join_kind(k: Ast.JoinKind) -> String:
  match k:
    case Ast.JoinInner{}: " INNER JOIN "
    case Ast.JoinLeft{}: " LEFT JOIN "

def render_distinct(d: Bool) -> String:
  match d:
    case True{}: "DISTINCT "
    case False{}: ""

def render_order_one(o: Ast.OrderBy) -> String:
  match o:
    case Ast.OrderBy{col, dir}:
      match dir:
        case Ast.Asc{}: quote_ident(col) ++ " ASC"
        case Ast.Desc{}: quote_ident(col) ++ " DESC"

def render_orders(xs: List<&2, Ast.OrderBy>) -> List<&2, String>:
  match xs:
    case Nil{}: Nil{}
    case Con{o, rest}: Con{render_order_one(o), render_orders(rest)}

def render_order_clause(xs: List<&2, Ast.OrderBy>) -> String:
  match xs:
    case Nil{}: ""
    case Con{o, rest}: " ORDER BY " ++ String.join(render_orders(Con{o, rest}), ", ")

def render_from_clause(mf: Maybe<&2, String>) -> String:
  match mf:
    case None{}: ""
    case Some{tbl}: " FROM " ++ quote_ident(tbl)

def render_alias(s: String, alias: Maybe<&2, String>) -> String:
  match alias:
    case None{}: s
    case Some{a}: s ++ " AS " ++ quote_ident(a)

def render_from_alias(mf: Maybe<&2, String>, alias: Maybe<&2, String>) -> String:
  match mf:
    case None{}: ""
    case Some{tbl}: " FROM " ++ render_alias(quote_ident(tbl), alias)

def render_returning(cols: List<&2, String>) -> String:
  match cols:
    case Nil{}: ""
    case Con{c, rest}: " RETURNING " ++ join_idents(Con{c, rest})

def render_conflict_target(target: List<&2, String>) -> String:
  match target:
    case Nil{}: ""
    case Con{t, rest}: "(" ++ join_idents(Con{t, rest}) ++ ")"

# Compile a list of parameter values into "?1, ?2, ...".
def compile_vals(vals: List<&2, Ast.Val>, st: St) -> Out:
  match vals:
    case Nil{}: Out{"", st}
    case Con{v, rest}:
      out_bind(st_push(st, v), s => st1 =>
        out_bind(compile_vals(rest, st1), tail => st2 =>
          Out{join_pair(s, ", ", tail), st2}))

def render_in_empty(neg: Bool) -> String:
  match neg:
    case True{}: "(1 = 1)"
    case False{}: "(0 = 1)"

def render_in_op(neg: Bool) -> String:
  match neg:
    case True{}: " NOT IN ("
    case False{}: " IN ("

def compile_in_vals(neg: Bool, lhs_sql: String, vals: List<&2, Ast.Val>, st: St) -> Out:
  match vals:
    case Nil{}: Out{render_in_empty(neg), st}
    case Con{v, rest}:
      out_wrap(compile_vals(Con{v, rest}, st), "(" ++ lhs_sql ++ render_in_op(neg), "))")

def render_in_lits(neg: Bool, lhs_sql: String, lits: List<&2, Ast.Lit>) -> String:
  match lits:
    case Nil{}: render_in_empty(neg)
    case Con{l, rest}:
      "(" ++ lhs_sql ++ render_in_op(neg) ++ String.join(render_lits(Con{l, rest}), ", ") ++ "))"

# Compile a scalar/aggregate Expr. Pure structural recursion on Expr.
def compile_expr(e: Ast.Expr, st: St) -> Out:
  match e:
    case Ast.EParam{val}:
      st_push(st, val)
    case Ast.ECol{name}:
      Out{quote_ident(name), st}
    case Ast.EQual{table, col}:
      Out{quote_ident(table) ++ "." ++ quote_ident(col), st}
    case Ast.EExcluded{col}:
      Out{"excluded." ++ quote_ident(col), st}
    case Ast.ENew{col}:
      Out{"NEW." ++ quote_ident(col), st}
    case Ast.EOld{col}:
      Out{"OLD." ++ quote_ident(col), st}
    case Ast.ERaise{act}:
      Out{render_raise(act), st}
    case Ast.ELitNull{}:
      Out{"NULL", st}
    case Ast.ELitText{value}:
      Out{quote_lit(value), st}
    case Ast.ELitNat{value}:
      Out{Nat.show(value), st}
    case Ast.ELitInt{neg, mag}:
      Out{render_signed_nat(neg, mag), st}
    case Ast.EBin{op, left, right}:
      out_bind(compile_expr(left, st), ls => st1 =>
        out_bind(compile_expr(right, st1), rs => st2 =>
          Out{"(" ++ ls ++ render_op(op) ++ rs ++ ")", st2}))
    case Ast.ENot{inner}:
      out_wrap(compile_expr(inner, st), "(NOT ", ")")
    case Ast.EBetween{inner, low, high}:
      out_bind(compile_expr(inner, st), se => st1 =>
        out_bind(compile_expr(low, st1), slo => st2 =>
          out_bind(compile_expr(high, st2), shi => st3 =>
            Out{"(" ++ se ++ " BETWEEN " ++ slo ++ " AND " ++ shi ++ ")", st3})))
    case Ast.EIsNull{inner}:
      out_wrap(compile_expr(inner, st), "(", " IS NULL)")
    case Ast.EIsNotNull{inner}:
      out_wrap(compile_expr(inner, st), "(", " IS NOT NULL)")
    case Ast.EIn{inner, vals}:
      out_bind(compile_expr(inner, st), lhs => st1 =>
        compile_in_vals(False{}, lhs, vals, st1))
    case Ast.ENotIn{inner, vals}:
      out_bind(compile_expr(inner, st), lhs => st1 =>
        compile_in_vals(True{}, lhs, vals, st1))
    case Ast.EInLit{inner, lits}:
      out_bind(compile_expr(inner, st), lhs => st1 =>
        Out{render_in_lits(False{}, lhs, lits), st1})
    case Ast.ENotInLit{inner, lits}:
      out_bind(compile_expr(inner, st), lhs => st1 =>
        Out{render_in_lits(True{}, lhs, lits), st1})
    case Ast.ECoalesce{a, b}:
      out_bind(compile_expr(a, st), sa => st1 =>
        out_bind(compile_expr(b, st1), sb => st2 =>
          Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}))
    case Ast.ENullIf{a, b}:
      out_bind(compile_expr(a, st), sa => st1 =>
        out_bind(compile_expr(b, st1), sb => st2 =>
          Out{"NULLIF(" ++ sa ++ ", " ++ sb ++ ")", st2}))
    case Ast.EMax{a, b}:
      out_bind(compile_expr(a, st), sa => st1 =>
        out_bind(compile_expr(b, st1), sb => st2 =>
          Out{"MAX(" ++ sa ++ ", " ++ sb ++ ")", st2}))
    case Ast.EMin{a, b}:
      out_bind(compile_expr(a, st), sa => st1 =>
        out_bind(compile_expr(b, st1), sb => st2 =>
          Out{"MIN(" ++ sa ++ ", " ++ sb ++ ")", st2}))
    case Ast.ESum{inner}:
      out_wrap(compile_expr(inner, st), "SUM(", ")")
    case Ast.EAvg{inner}:
      out_wrap(compile_expr(inner, st), "AVG(", ")")
    case Ast.ECount{inner}:
      out_wrap(compile_expr(inner, st), "COUNT(", ")")
    case Ast.ECountDistinct{inner}:
      out_wrap(compile_expr(inner, st), "COUNT(DISTINCT ", ")")
    case Ast.ECountAll{}:
      Out{"COUNT(*)", st}
    case Ast.ELength{inner}:
      out_wrap(compile_expr(inner, st), "length(", ")")
    case Ast.ELower{inner}:
      out_wrap(compile_expr(inner, st), "lower(", ")")
    case Ast.EUpper{inner}:
      out_wrap(compile_expr(inner, st), "upper(", ")")
    case Ast.ECase{cond, then_e, else_e}:
      out_bind(compile_expr(cond, st), sc => st1 =>
        out_bind(compile_expr(then_e, st1), st_sql => st2 =>
          out_bind(compile_expr(else_e, st2), se => st3 =>
            Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " ELSE " ++ se ++ " END)", st3})))
    case Ast.ECast{inner, ct}:
      out_wrap(compile_expr(inner, st), "CAST(", " AS " ++ render_cast_type(ct) ++ ")")
    case Ast.EJsonValid{inner}:
      out_wrap(compile_expr(inner, st), "json_valid(", ")")
    case Ast.EJsonExtract{doc, path}:
      out_wrap(compile_expr(doc, st), "json_extract(", ", " ++ quote_lit(path) ++ ")")

def compile_maybe_expr(pre: String, m: Maybe<&2, Ast.Expr>, st: St) -> Out:
  match m:
    case None{}: Out{"", st}
    case Some{e}: out_wrap(compile_expr(e, st), pre, "")

def compile_exprs(xs: List<&2, Ast.Expr>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{e, rest}:
      out_bind(compile_expr(e, st), s => st1 =>
        out_bind(compile_exprs(rest, st1), tail => st2 =>
          Out{join_pair(s, ", ", tail), st2}))

def compile_expr_rows(rows: List<&2, List<&2, Ast.Expr>>, st: St) -> Out:
  match rows:
    case Nil{}: Out{"", st}
    case Con{row, rest}:
      out_bind(compile_exprs(row, st), s => st1 =>
        out_bind(compile_expr_rows(rest, st1), tail => st2 =>
          Out{join_pair("(" ++ s ++ ")", ", ", tail), st2}))

def compile_joins(js: List<&2, Ast.Join>, st: St) -> Out:
  match js:
    case Nil{}: Out{"", st}
    case Con{j, rest}:
      match j:
        case Ast.Join{kind, table, on}:
          out_bind(compile_expr(on, st), on_sql => st1 =>
            out_bind(compile_joins(rest, st1), tail => st2 =>
              Out{render_join_kind(kind) ++ quote_ident(table) ++ " ON " ++ on_sql ++ tail, st2}))
        case Ast.JoinAlias{kind, table, alias, on}:
          out_bind(compile_expr(on, st), on_sql => st1 =>
            out_bind(compile_joins(rest, st1), tail => st2 =>
              Out{render_join_kind(kind) ++ quote_ident(table) ++ " AS " ++ quote_ident(alias) ++ " ON " ++ on_sql ++ tail, st2}))

def compile_select_items(xs: List<&2, Ast.SelectItem>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{item, rest}:
      match item:
        case Ast.SelItem{expr, alias}:
          out_bind(compile_expr(expr, st), s => st1 =>
            out_bind(compile_select_items(rest, st1), tail => st2 =>
              Out{join_pair(render_alias(s, alias), ", ", tail), st2}))

def compile_subquery(sq: Ast.SubQuery, st: St) -> Out:
  match sq:
    case Ast.SubQuery{from, items, filter, order_by, limit}:
      out_bind(compile_select_items(items, st), item_sql => st1 =>
        out_bind(compile_maybe_expr(" WHERE ", filter, st1), where_sql => st2 =>
          out_bind(compile_maybe_expr(" LIMIT ", limit, st2), limit_sql => st3 =>
            Out{"SELECT " ++ item_sql ++ render_from_clause(from) ++ where_sql ++ render_order_clause(order_by) ++ limit_sql, st3})))

def compile_pred(p: Ast.Pred, st: St) -> Out:
  match p:
    case Ast.PExpr{e}:
      compile_expr(e, st)
    case Ast.PAnd{left, right}:
      out_bind(compile_pred(left, st), ls => st1 =>
        out_bind(compile_pred(right, st1), rs => st2 =>
          Out{"(" ++ ls ++ " AND " ++ rs ++ ")", st2}))
    case Ast.POr{left, right}:
      out_bind(compile_pred(left, st), ls => st1 =>
        out_bind(compile_pred(right, st1), rs => st2 =>
          Out{"(" ++ ls ++ " OR " ++ rs ++ ")", st2}))
    case Ast.PSubCmp{op, sub, rhs}:
      out_bind(compile_subquery(sub, st), sub_sql => st1 =>
        out_bind(compile_expr(rhs, st1), rhs_sql => st2 =>
          Out{"((" ++ sub_sql ++ ")" ++ render_op(op) ++ rhs_sql ++ ")", st2}))
    case Ast.PTupleEq{cols, sub}:
      out_wrap(compile_subquery(sub, st), "((" ++ join_idents(cols) ++ ") = (", "))")
    case Ast.PExists{sub}:
      out_wrap(compile_subquery(sub, st), "EXISTS (", ")")
    case Ast.PNotExists{sub}:
      out_wrap(compile_subquery(sub, st), "NOT EXISTS (", ")")

def compile_maybe_pred(pre: String, mp: Maybe<&2, Ast.Pred>, st: St) -> Out:
  match mp:
    case None{}: Out{"", st}
    case Some{p}: out_wrap(compile_pred(p, st), pre, "")

def compile_select(sq: Ast.SelectQuery, st: St) -> Out:
  match sq:
    case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
      out_bind(compile_select_items(items, st), item_sql => st1 =>
        out_bind(compile_joins(joins, st1), join_sql => st2 =>
          out_bind(compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 =>
            out_bind(compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 =>
              out_bind(compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 =>
                Out{"SELECT " ++ render_distinct(distinct) ++ item_sql ++ render_from_clause(from) ++ join_sql ++ where_sql ++ render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5})))))

def compile_select_ex(sq: Ast.SelectQuery, from_alias: Maybe<&2, String>, group_by: List<&2, String>, having: Maybe<&2, Ast.Pred>, st: St) -> Out:
  match sq:
    case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
      out_bind(compile_select_items(items, st), item_sql => st1 =>
        out_bind(compile_joins(joins, st1), join_sql => st2 =>
          out_bind(compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 =>
            out_bind(compile_maybe_pred(" HAVING ", having, st3), having_sql => st4 =>
              out_bind(compile_maybe_expr(" LIMIT ", limit, st4), limit_sql => st5 =>
                out_bind(compile_maybe_expr(" OFFSET ", offset, st5), offset_sql => st6 =>
                  Out{"SELECT " ++ render_distinct(distinct) ++ item_sql ++ render_from_alias(from, from_alias) ++ join_sql ++ where_sql ++ render_group_clause(group_by) ++ having_sql ++ render_order_clause(order_by) ++ limit_sql ++ offset_sql, st6}))))))

def compile_assigns(xs: List<&2, Ast.Assign>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{a, rest}:
      match a:
        case Ast.Assign{col, expr}:
          out_bind(compile_expr(expr, st), s => st1 =>
            out_bind(compile_assigns(rest, st1), tail => st2 =>
              Out{join_pair(quote_ident(col) ++ " = " ++ s, ", ", tail), st2}))

def compile_insert_source(src: Ast.InsertSource, st: St) -> Out:
  match src:
    case Ast.InsValues{exprs}:
      out_wrap(compile_exprs(exprs, st), "VALUES (", ")")
    case Ast.InsMultiValues{rows}:
      out_wrap(compile_expr_rows(rows, st), "VALUES ", "")
    case Ast.InsSelect{sub}:
      compile_select(sub, st)

def compile_conflict(c: Ast.Conflict, st: St) -> Out:
  match c:
    case Ast.NoConflict{}:
      Out{"", st}
    case Ast.DoNothing{target}:
      Out{" ON CONFLICT" ++ render_conflict_target(target) ++ " DO NOTHING", st}
    case Ast.DoUpdate{target, sets}:
      out_wrap(compile_assigns(sets, st),
        " ON CONFLICT" ++ render_conflict_target(target) ++ " DO UPDATE SET ", "")
    case Ast.DoUpdateWhere{target, target_where, sets}:
      out_bind(compile_expr(target_where, st), w_sql => st1 =>
        out_bind(compile_assigns(sets, st1), s_sql => st2 =>
          Out{" ON CONFLICT" ++ render_conflict_target(target) ++ " WHERE " ++ w_sql ++ " DO UPDATE SET " ++ s_sql, st2}))

def compile_query_st(q: Ast.Query, st: St) -> Out:
  match q:
    case Ast.QSelect{sq}:
      compile_select(sq, st)
    case Ast.QSelectEx{sq, from_alias, group_by, having}:
      compile_select_ex(sq, from_alias, group_by, having, st)
    case Ast.QUnion{all, left, right}:
      out_bind(compile_query_st(left, st), ls => st1 =>
        out_bind(compile_query_st(right, st1), rs => st2 =>
          Out{ls ++ render_union_kw(all) ++ rs, st2}))
    case Ast.QInsert{table, cols, source, conflict, returning}:
      head : String = "INSERT INTO " ++ quote_ident(table) ++ " (" ++ join_idents(cols) ++ ") "
      out_bind(compile_insert_source(source, st), src_sql => st1 =>
        out_bind(compile_conflict(conflict, st1), conf_sql => st2 =>
          Out{head ++ src_sql ++ conf_sql ++ render_returning(returning), st2}))
    case Ast.QUpdate{table, sets, filter, returning}:
      out_bind(compile_assigns(sets, st), set_sql => st1 =>
        out_bind(compile_maybe_pred(" WHERE ", filter, st1), where_sql => st2 =>
          Out{"UPDATE " ++ quote_ident(table) ++ " SET " ++ set_sql ++ where_sql ++ render_returning(returning), st2}))
    case Ast.QDelete{table, filter, returning}:
      out_bind(compile_maybe_pred(" WHERE ", filter, st), where_sql => st1 =>
        Out{"DELETE FROM " ++ quote_ident(table) ++ where_sql ++ render_returning(returning), st1})
    case Ast.QWith{name, cte, body}:
      out_bind(compile_select(cte, st), cte_sql => st1 =>
        out_bind(compile_query_st(body, st1), body_sql => st2 =>
          Out{"WITH " ++ quote_ident(name) ++ " AS (" ++ cte_sql ++ ") " ++ body_sql, st2}))
    case Ast.QRaw{sql, params}:
      Out{sql, st_append_params(params, st)}

def out_to_stmt(o: Out) -> Ast.SqlStmt:
  match o:
    case Out{sql, st}:
      Ast.SqlStmt{sql, st_params(st)}

def stmt_sql(s: Ast.SqlStmt) -> String:
  match s:
    case Ast.SqlStmt{sql, _}: sql

def stmt_params(s: Ast.SqlStmt) -> List<&2, Ast.Val>:
  match s:
    case Ast.SqlStmt{_, params}: params

def compile(q: Ast.Query) -> Ast.SqlStmt:
  out_to_stmt(compile_query_st(q, st_init()))

def compile_all(qs: List<&2, Ast.Query>) -> List<&2, Ast.SqlStmt>:
  match qs:
    case Nil{}: Nil{}
    case Con{q, rest}: Con{compile(q), compile_all(rest)}

# Parallel fork-join batch compilation: splits batches into a balanced binary
# tree and compiles chunks concurrently across CPU cores via Bend2 fork-join.
def par_compile_all(qs: List<&2, Ast.Query>) -> List<&2, Ast.SqlStmt>:
  Par.par_batch(
    ~Ast.Query,
    ~List<&2, Ast.SqlStmt>,
    ~xs => compile_all(xs),
    ~a => b => List.append(&2, Ast.SqlStmt, a, b),
    4n,
    qs
  )
