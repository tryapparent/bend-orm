import Base
import ./ast.bend as Ast
import ./parallel.bend as Par

type St is Data:
  St{next: Nat, rev_params: List<&2, Ast.Val>}

type Out is Data:
  Out{sql: String, st: St}

def st_init() -> St: St{1n, Nil{}}

def st_push(st: St, val: Ast.Val) -> Out:
  match st:
    case St{+next, rev}: Out{"?" ++ Nat.show(next), St{Succ{next}, Con{val, rev}}}

def st_push_val(st: St, val: Ast.Val) -> St:
  match st:
    case St{next, rev}: St{Succ{next}, Con{val, rev}}

def st_append_params(vals: List<&2, Ast.Val>, st: St) -> St:
  match vals:
    case Nil{}: st
    case Con{v, rest}: st_append_params(rest, st_push_val(st, v))

def st_params(st: St) -> List<&2, Ast.Val>:
  match st:
    case St{_, rev}: List.reverse(&2, Ast.Val, rev)

def out_bind(o: Out, f: String -> St -> Out) -> Out:
  match o:
    case Out{s, st}: f(s, st)

def out_wrap(o: Out, pre: String, post: String) -> Out:
  match o:
    case Out{s, st}: Out{pre ++ s ++ post, st}

def out_st(o: Out) -> St:
  match o:
    case Out{_, st}: st

def quote_ident(name: String) -> String: Ast.quote_ident(name)
def quote_lit(s: String) -> String: Ast.quote_lit(s)
def render_signed_nat(neg: Bool, mag: Nat) -> String: Ast.render_signed_nat(neg, mag)
def render_lit(lit: Ast.Lit) -> String: Ast.render_lit(lit)
def join_idents(cols: List<&2, String>) -> String: Ast.join_idents(cols)
def join_pair(a: String, sep: String, b: String) -> String: Ast.join_pair(a, sep, b)
def render_op(op: Ast.BinOp) -> String: Ast.render_op(op)
def render_raise(act: Ast.RaiseAction) -> String: Ast.render_raise(act)
def render_in_op(neg: Bool) -> String: Ast.render_in_op(neg)
def render_in_lits(neg: Bool, lhs_sql: String, lits: List<&2, Ast.Lit>) -> String: Ast.render_in_lits(neg, lhs_sql, lits)

def compile_vals(vals: List<&2, Ast.Val>, st: St) -> Out:
  match vals:
    case Nil{}: Out{"", st}
    case Con{v, rest}:
      out_bind(st_push(st, v), s => st1 =>
        out_bind(compile_vals(rest, st1), tail => st2 =>
          Out{Ast.join_pair(s, ", ", tail), st2}))

def compile_in_vals(neg: Bool, lhs_sql: String, vals: List<&2, Ast.Val>, st: St) -> Out:
  match vals:
    case Nil{}: Out{Ast.render_in_empty(neg), st}
    case Con{v, rest}:
      out_wrap(compile_vals(Con{v, rest}, st), "(" ++ lhs_sql ++ Ast.render_in_op(neg), "))")

def compile_expr(e: Ast.Expr, st: St) -> Out:
  match e:
    case Ast.EParam{val}: st_push(st, val)
    case Ast.EParamAt{slot}: Out{"?" ++ Ast.u32_show(slot), st}
    case Ast.ECol{name}: Out{Ast.quote_ident(name), st}
    case Ast.EQual{table, col}: Out{Ast.quote_ident(table) ++ "." ++ Ast.quote_ident(col), st}
    case Ast.EExcluded{col}: Out{"excluded." ++ Ast.quote_ident(col), st}
    case Ast.ENew{col}: Out{"NEW." ++ Ast.quote_ident(col), st}
    case Ast.EOld{col}: Out{"OLD." ++ Ast.quote_ident(col), st}
    case Ast.ERaise{act}: Out{Ast.render_raise(act), st}
    case Ast.ELitNull{}: Out{"NULL", st}
    case Ast.ELitText{value}: Out{Ast.quote_lit(value), st}
    case Ast.ELitNat{value}: Out{Nat.show(value), st}
    case Ast.ELitInt{neg, mag}: Out{Ast.render_signed_nat(neg, mag), st}
    case Ast.ELitNum{ds}: Out{Ast.sanitize_int_digits(ds), st}
    case Ast.EBin{op, left, right}:
      out_bind(compile_expr(left, st), ls => st1 =>
        out_bind(compile_expr(right, st1), rs => st2 =>
          Out{"(" ++ ls ++ Ast.render_op(op) ++ rs ++ ")", st2}))
    case Ast.ENot{inner}: out_wrap(compile_expr(inner, st), "(NOT ", ")")
    case Ast.EBetween{inner, low, high}:
      out_bind(compile_expr(inner, st), se => st1 =>
        out_bind(compile_expr(low, st1), slo => st2 =>
          out_bind(compile_expr(high, st2), shi => st3 =>
            Out{"(" ++ se ++ " BETWEEN " ++ slo ++ " AND " ++ shi ++ ")", st3})))
    case Ast.EIsNull{inner}: out_wrap(compile_expr(inner, st), "(", " IS NULL)")
    case Ast.EIsNotNull{inner}: out_wrap(compile_expr(inner, st), "(", " IS NOT NULL)")
    case Ast.EIn{inner, vals}:
      out_bind(compile_expr(inner, st), lhs => st1 => compile_in_vals(False{}, lhs, vals, st1))
    case Ast.ENotIn{inner, vals}:
      out_bind(compile_expr(inner, st), lhs => st1 => compile_in_vals(True{}, lhs, vals, st1))
    case Ast.EInLit{inner, lits}:
      out_bind(compile_expr(inner, st), lhs => st1 => Out{Ast.render_in_lits(False{}, lhs, lits), st1})
    case Ast.ENotInLit{inner, lits}:
      out_bind(compile_expr(inner, st), lhs => st1 => Out{Ast.render_in_lits(True{}, lhs, lits), st1})
    case Ast.ECoalesce{a, b}:
      out_bind(compile_expr(a, st), sa => st1 =>
        out_bind(compile_expr(b, st1), sb => st2 => Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}))
    case Ast.ENullIf{a, b}:
      out_bind(compile_expr(a, st), sa => st1 =>
        out_bind(compile_expr(b, st1), sb => st2 => Out{"NULLIF(" ++ sa ++ ", " ++ sb ++ ")", st2}))
    case Ast.EMax{a, b}:
      out_bind(compile_expr(a, st), sa => st1 =>
        out_bind(compile_expr(b, st1), sb => st2 => Out{"MAX(" ++ sa ++ ", " ++ sb ++ ")", st2}))
    case Ast.EMin{a, b}:
      out_bind(compile_expr(a, st), sa => st1 =>
        out_bind(compile_expr(b, st1), sb => st2 => Out{"MIN(" ++ sa ++ ", " ++ sb ++ ")", st2}))
    case Ast.EMaxAgg{inner}: out_wrap(compile_expr(inner, st), "MAX(", ")")
    case Ast.EMinAgg{inner}: out_wrap(compile_expr(inner, st), "MIN(", ")")
    case Ast.ESum{inner}: out_wrap(compile_expr(inner, st), "SUM(", ")")
    case Ast.EAvg{inner}: out_wrap(compile_expr(inner, st), "AVG(", ")")
    case Ast.ECount{inner}: out_wrap(compile_expr(inner, st), "COUNT(", ")")
    case Ast.ECountDistinct{inner}: out_wrap(compile_expr(inner, st), "COUNT(DISTINCT ", ")")
    case Ast.ECountAll{}: Out{"COUNT(*)", st}
    case Ast.ELength{inner}: out_wrap(compile_expr(inner, st), "length(", ")")
    case Ast.ELower{inner}: out_wrap(compile_expr(inner, st), "lower(", ")")
    case Ast.EUpper{inner}: out_wrap(compile_expr(inner, st), "upper(", ")")
    case Ast.ESubstr{inner, start}:
      out_bind(compile_expr(inner, st), se => st1 =>
        out_bind(compile_expr(start, st1), ss => st2 => Out{"substr(" ++ se ++ ", " ++ ss ++ ")", st2}))
    case Ast.ESubstrLen{inner, start, len}:
      out_bind(compile_expr(inner, st), se => st1 =>
        out_bind(compile_expr(start, st1), ss => st2 =>
          out_bind(compile_expr(len, st2), sl => st3 => Out{"substr(" ++ se ++ ", " ++ ss ++ ", " ++ sl ++ ")", st3})))
    case Ast.ECase{cond, then_e, else_e}:
      out_bind(compile_expr(cond, st), sc => st1 =>
        out_bind(compile_expr(then_e, st1), st_sql => st2 =>
          out_bind(compile_expr(else_e, st2), se => st3 =>
            Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " ELSE " ++ se ++ " END)", st3})))
    case Ast.ECaseOpt{cond, then_e}:
      out_bind(compile_expr(cond, st), sc => st1 =>
        out_bind(compile_expr(then_e, st1), st_sql => st2 =>
          Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " END)", st2}))
    case Ast.ECast{inner, ct}:
      out_wrap(compile_expr(inner, st), "CAST(", " AS " ++ Ast.render_cast_type(ct) ++ ")")
    case Ast.EJsonValid{inner}: out_wrap(compile_expr(inner, st), "json_valid(", ")")
    case Ast.EJsonExtract{doc, path}:
      out_wrap(compile_expr(doc, st), "json_extract(", ", " ++ Ast.quote_lit(path) ++ ")")
    case Ast.EJsonType{inner}: out_wrap(compile_expr(inner, st), "json_type(", ")")
    case Ast.EJsonTypePath{doc, path}:
      out_wrap(compile_expr(doc, st), "json_type(", ", " ++ Ast.quote_lit(path) ++ ")")
    case Ast.EJsonArrayLength{inner}: out_wrap(compile_expr(inner, st), "json_array_length(", ")")
    case Ast.EJsonGroupArray{inner}: out_wrap(compile_expr(inner, st), "json_group_array(", ")")
    case Ast.EJsonObj{inner}: out_wrap(compile_expr(inner, st), "json_object(", ")")
    case Ast.EJsonPair1{k, v}: out_wrap(compile_expr(v, st), Ast.quote_lit(k) ++ ", ", "")
    case Ast.EJsonPairCons{k, v, rest}:
      out_bind(compile_expr(v, st), vs => st1 =>
        out_bind(compile_expr(rest, st1), rs => st2 =>
          Out{Ast.quote_lit(k) ++ ", " ++ vs ++ ", " ++ rs, st2}))
    case Ast.EChanges{}: Out{"changes()", st}
    case Ast.EStar{}: Out{"*", st}

def compile_maybe_expr(pre: String, m: Maybe<&2, Ast.Expr>, st: St) -> Out:
  match m:
    case None{}: Out{"", st}
    case Some{e}: out_wrap(compile_expr(e, st), pre, "")

def compile_exprs(xs: List<&2, Ast.Expr>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{e, rest}:
      out_bind(compile_expr(e, st), s => st1 =>
        out_bind(compile_exprs(rest, st1), tail => st2 => Out{Ast.join_pair(s, ", ", tail), st2}))

def compile_expr_rows(rows: List<&2, List<&2, Ast.Expr>>, st: St) -> Out:
  match rows:
    case Nil{}: Out{"", st}
    case Con{row, rest}:
      out_bind(compile_exprs(row, st), s => st1 =>
        out_bind(compile_expr_rows(rest, st1), tail => st2 => Out{Ast.join_pair("(" ++ s ++ ")", ", ", tail), st2}))

def compile_order_one(o: Ast.OrderBy, st: St) -> Out:
  match o:
    case Ast.OrderBy{col, dir}: Out{Ast.quote_ident(col) ++ Ast.render_dir(dir), st}
    case Ast.OrderByExpr{e, dir}: out_wrap(compile_expr(e, st), "", Ast.render_dir(dir))

def compile_order_list(xs: List<&2, Ast.OrderBy>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{o, rest}:
      out_bind(compile_order_one(o, st), s => st1 =>
        out_bind(compile_order_list(rest, st1), tail => st2 => Out{Ast.join_pair(s, ", ", tail), st2}))

def compile_order_clause(xs: List<&2, Ast.OrderBy>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{o, rest}: out_wrap(compile_order_list(Con{o, rest}, st), " ORDER BY ", "")

def compile_from_source(mf: Maybe<&2, Ast.FromSource>, st: St) -> Out:
  match mf:
    case None{}: Out{"", st}
    case Some{fs}:
      match fs:
        case Ast.FromTable{name, alias}: Out{" FROM " ++ Ast.render_alias(Ast.quote_ident(name), alias), st}
        case Ast.FromJsonEach{arg, alias}:
          out_bind(compile_expr(arg, st), s => st1 =>
            Out{" FROM " ++ Ast.render_alias("json_each(" ++ s ++ ")", alias), st1})

def compile_joins(js: List<&2, Ast.Join>, st: St) -> Out:
  match js:
    case Nil{}: Out{"", st}
    case Con{j, rest}:
      match j:
        case Ast.Join{kind, table, on}:
          out_bind(compile_expr(on, st), on_sql => st1 =>
            out_bind(compile_joins(rest, st1), tail => st2 =>
              Out{Ast.render_join_kind(kind) ++ Ast.quote_ident(table) ++ " ON " ++ on_sql ++ tail, st2}))
        case Ast.JoinAlias{kind, table, alias, on}:
          out_bind(compile_expr(on, st), on_sql => st1 =>
            out_bind(compile_joins(rest, st1), tail => st2 =>
              Out{Ast.render_join_kind(kind) ++ Ast.quote_ident(table) ++ " AS " ++ Ast.quote_ident(alias) ++ " ON " ++ on_sql ++ tail, st2}))
        case Ast.JoinUsing{kind, table, alias, cols}:
          out_bind(compile_joins(rest, st), tail => st1 =>
            Out{Ast.render_join_kind(kind) ++ Ast.render_alias(Ast.quote_ident(table), alias) ++ " USING (" ++ Ast.join_idents(cols) ++ ")" ++ tail, st1})

def compile_select_items(xs: List<&2, Ast.SelectItem>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{item, rest}:
      match item:
        case Ast.SelItem{expr, alias}:
          out_bind(compile_expr(expr, st), s => st1 =>
            out_bind(compile_select_items(rest, st1), tail => st2 =>
              Out{Ast.join_pair(Ast.render_alias(s, alias), ", ", tail), st2}))

def compile_returning_items(xs: List<&2, Ast.SelectItem>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{i, rest}: out_wrap(compile_select_items(Con{i, rest}, st), " RETURNING ", "")

def compile_subquery(sq: Ast.SubQuery, st: St) -> Out:
  match sq:
    case Ast.SubQuery{from, items, filter, order_by, limit}:
      out_bind(compile_select_items(items, st), item_sql => st1 =>
        out_bind(compile_maybe_expr(" WHERE ", filter, st1), where_sql => st2 =>
          out_bind(compile_order_clause(order_by, st2), ord_sql => st3 =>
            out_bind(compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 =>
              Out{"SELECT " ++ item_sql ++ Ast.render_from_clause(from) ++ where_sql ++ ord_sql ++ limit_sql, st4}))))

def compile_subquery1(sq: Ast.SubQuery1, st: St) -> Out:
  match sq:
    case Ast.SubQuery1{distinct, from, joins, items, filter, group_by, having, order_by, limit}:
      out_bind(compile_select_items(items, st), isql => st1 =>
        out_bind(compile_from_source(from, st1), fsql => st2 =>
          out_bind(compile_joins(joins, st2), jsql => st3 =>
            out_bind(compile_maybe_expr(" WHERE ", filter, st3), wsql => st4 =>
              out_bind(compile_maybe_expr(" HAVING ", having, st4), hsql => st5 =>
                out_bind(compile_order_clause(order_by, st5), osql => st6 =>
                  out_bind(compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 =>
                    Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7})))))))

def compile_subctes(xs: List<&2, Ast.SubCte>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{c, rest}:
      match c:
        case Ast.SubCte{name, q}:
          out_bind(compile_subquery1(q, st), s => st1 =>
            out_bind(compile_subctes(rest, st1), tail => st2 =>
              Out{Ast.join_pair(Ast.quote_ident(name) ++ " AS (" ++ s ++ ")", ", ", tail), st2}))

def compile_subcte_clause(xs: List<&2, Ast.SubCte>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{c, rest}: out_wrap(compile_subctes(Con{c, rest}, st), "WITH ", " ")

def compile_subpred(p: Ast.SubPred, st: St) -> Out:
  match p:
    case Ast.SpExpr{e}: compile_expr(e, st)
    case Ast.SpAnd{l, r}:
      out_bind(compile_subpred(l, st), ls => st1 =>
        out_bind(compile_subpred(r, st1), rs => st2 => Out{"(" ++ ls ++ " AND " ++ rs ++ ")", st2}))
    case Ast.SpOr{l, r}:
      out_bind(compile_subpred(l, st), ls => st1 =>
        out_bind(compile_subpred(r, st1), rs => st2 => Out{"(" ++ ls ++ " OR " ++ rs ++ ")", st2}))
    case Ast.SpNot{inner}: out_wrap(compile_subpred(inner, st), "(NOT ", ")")
    case Ast.SpExists{sub}: out_wrap(compile_subquery1(sub, st), "EXISTS (", ")")
    case Ast.SpNotExists{sub}: out_wrap(compile_subquery1(sub, st), "NOT EXISTS (", ")")
    case Ast.SpInSub{e, sub}:
      out_bind(compile_expr(e, st), lhs => st1 =>
        out_bind(compile_subquery1(sub, st1), ss => st2 => Out{"(" ++ lhs ++ " IN (" ++ ss ++ "))", st2}))
    case Ast.SpNotInSub{e, sub}:
      out_bind(compile_expr(e, st), lhs => st1 =>
        out_bind(compile_subquery1(sub, st1), ss => st2 => Out{"(" ++ lhs ++ " NOT IN (" ++ ss ++ "))", st2}))
    case Ast.SpSubCmp{op, sub, rhs}:
      out_bind(compile_subquery1(sub, st), ss => st1 =>
        out_bind(compile_expr(rhs, st1), rs => st2 => Out{"((" ++ ss ++ ")" ++ Ast.render_op(op) ++ rs ++ ")", st2}))

def compile_maybe_subpred(pre: String, mp: Maybe<&2, Ast.SubPred>, st: St) -> Out:
  match mp:
    case None{}: Out{"", st}
    case Some{p}: out_wrap(compile_subpred(p, st), pre, "")

def compile_subquery2(sq: Ast.SubQuery2, st: St) -> Out:
  match sq:
    case Ast.SubQuery2{distinct, ctes, from, joins, items, filter, group_by, having, order_by, limit}:
      out_bind(compile_subcte_clause(ctes, st), csql => st1 =>
        out_bind(compile_select_items(items, st1), isql => st2 =>
          out_bind(compile_from_source(from, st2), fsql => st3 =>
            out_bind(compile_joins(joins, st3), jsql => st4 =>
              out_bind(compile_maybe_subpred(" WHERE ", filter, st4), wsql => st5 =>
                out_bind(compile_maybe_subpred(" HAVING ", having, st5), hsql => st6 =>
                  out_bind(compile_order_clause(order_by, st6), osql => st7 =>
                    out_bind(compile_maybe_expr(" LIMIT ", limit, st7), lsql => st8 =>
                      Out{csql ++ "SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st8}))))))))

def compile_subexpr(e: Ast.SubExpr, st: St) -> Out:
  match e:
    case Ast.SeExpr{inner}: compile_expr(inner, st)
    case Ast.SeSub{sub}: out_wrap(compile_subquery2(sub, st), "(", ")")
    case Ast.SeCoalesce{a, b}:
      out_bind(compile_subexpr(a, st), sa => st1 =>
        out_bind(compile_subexpr(b, st1), sb => st2 => Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}))
    case Ast.SeBin{op, l, r}:
      out_bind(compile_subexpr(l, st), ls => st1 =>
        out_bind(compile_subexpr(r, st1), rs => st2 => Out{"(" ++ ls ++ Ast.render_op(op) ++ rs ++ ")", st2}))
    case Ast.SeExists{sub}: out_wrap(compile_subquery2(sub, st), "EXISTS (", ")")
    case Ast.SeNotExists{sub}: out_wrap(compile_subquery2(sub, st), "NOT EXISTS (", ")")
    case Ast.SeJsonGroupArray{inner}: out_wrap(compile_subexpr(inner, st), "json_group_array(", ")")
    case Ast.SeJsonObj{inner}: out_wrap(compile_subexpr(inner, st), "json_object(", ")")
    case Ast.SeJsonPair1{k, v}: out_wrap(compile_subexpr(v, st), Ast.quote_lit(k) ++ ", ", "")
    case Ast.SeJsonPairCons{k, v, rest}:
      out_bind(compile_subexpr(v, st), vs => st1 =>
        out_bind(compile_subexpr(rest, st1), rs => st2 =>
          Out{Ast.quote_lit(k) ++ ", " ++ vs ++ ", " ++ rs, st2}))

def compile_rich_items(xs: List<&2, Ast.RichSelectItem>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{item, rest}:
      match item:
        case Ast.RichSel{expr, alias}:
          out_bind(compile_subexpr(expr, st), s => st1 =>
            out_bind(compile_rich_items(rest, st1), tail => st2 =>
              Out{Ast.join_pair(Ast.render_alias(s, alias), ", ", tail), st2}))

def compile_rich_order_one(o: Ast.RichOrderBy, st: St) -> Out:
  match o:
    case Ast.ROrdCol{col, dir}: Out{Ast.quote_ident(col) ++ Ast.render_dir(dir), st}
    case Ast.ROrdExpr{e, dir}: out_wrap(compile_expr(e, st), "", Ast.render_dir(dir))
    case Ast.ROrdExists{sub, dir}: out_wrap(compile_subquery1(sub, st), "EXISTS (", ")" ++ Ast.render_dir(dir))

def compile_rich_order_list(xs: List<&2, Ast.RichOrderBy>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{o, rest}:
      out_bind(compile_rich_order_one(o, st), s => st1 =>
        out_bind(compile_rich_order_list(rest, st1), tail => st2 => Out{Ast.join_pair(s, ", ", tail), st2}))

def compile_rich_order_clause(xs: List<&2, Ast.RichOrderBy>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{o, rest}: out_wrap(compile_rich_order_list(Con{o, rest}, st), " ORDER BY ", "")

def compile_pred(p: Ast.Pred, st: St) -> Out:
  match p:
    case Ast.PExpr{e}: compile_expr(e, st)
    case Ast.PSubExpr{e}: compile_subexpr(e, st)
    case Ast.PAnd{l, r}:
      out_bind(compile_pred(l, st), ls => st1 =>
        out_bind(compile_pred(r, st1), rs => st2 => Out{"(" ++ ls ++ " AND " ++ rs ++ ")", st2}))
    case Ast.POr{l, r}:
      out_bind(compile_pred(l, st), ls => st1 =>
        out_bind(compile_pred(r, st1), rs => st2 => Out{"(" ++ ls ++ " OR " ++ rs ++ ")", st2}))
    case Ast.PNot{inner}: out_wrap(compile_pred(inner, st), "(NOT ", ")")
    case Ast.PSubCmp{op, sub, rhs}:
      out_bind(compile_subquery(sub, st), ss => st1 =>
        out_bind(compile_expr(rhs, st1), rs => st2 => Out{"((" ++ ss ++ ")" ++ Ast.render_op(op) ++ rs ++ ")", st2}))
    case Ast.PTupleEq{cols, sub}:
      out_wrap(compile_subquery(sub, st), "((" ++ Ast.join_idents(cols) ++ ") = (", "))")
    case Ast.PExists{sub}: out_wrap(compile_subquery(sub, st), "EXISTS (", ")")
    case Ast.PNotExists{sub}: out_wrap(compile_subquery(sub, st), "NOT EXISTS (", ")")
    case Ast.PExists2{sub}: out_wrap(compile_subquery2(sub, st), "EXISTS (", ")")
    case Ast.PNotExists2{sub}: out_wrap(compile_subquery2(sub, st), "NOT EXISTS (", ")")
    case Ast.PInSub{e, sub}:
      out_bind(compile_expr(e, st), lhs => st1 =>
        out_bind(compile_subquery(sub, st1), ss => st2 => Out{"(" ++ lhs ++ " IN (" ++ ss ++ "))", st2}))
    case Ast.PInSub2{e, sub}:
      out_bind(compile_expr(e, st), lhs => st1 =>
        out_bind(compile_subquery2(sub, st1), ss => st2 => Out{"(" ++ lhs ++ " IN (" ++ ss ++ "))", st2}))
    case Ast.PNotInSub2{e, sub}:
      out_bind(compile_expr(e, st), lhs => st1 =>
        out_bind(compile_subquery2(sub, st1), ss => st2 => Out{"(" ++ lhs ++ " NOT IN (" ++ ss ++ "))", st2}))

def compile_maybe_pred(pre: String, mp: Maybe<&2, Ast.Pred>, st: St) -> Out:
  match mp:
    case None{}: Out{"", st}
    case Some{p}: out_wrap(compile_pred(p, st), pre, "")

def compile_select(sq: Ast.SelectQuery, st: St) -> Out:
  match sq:
    case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
      out_bind(compile_select_items(items, st), isql => st1 =>
        out_bind(compile_joins(joins, st1), jsql => st2 =>
          out_bind(compile_maybe_pred(" WHERE ", filter, st2), wsql => st3 =>
            out_bind(compile_order_clause(order_by, st3), osql => st4 =>
              out_bind(compile_maybe_expr(" LIMIT ", limit, st4), lsql => st5 =>
                out_bind(compile_maybe_expr(" OFFSET ", offset, st5), fsql => st6 =>
                  Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_clause(from) ++ jsql ++ wsql ++ osql ++ lsql ++ fsql, st6}))))))

def compile_select_ex(sq: Ast.SelectQuery, from_alias: Maybe<&2, String>, group_by: List<&2, String>, having: Maybe<&2, Ast.Pred>, st: St) -> Out:
  match sq:
    case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
      out_bind(compile_select_items(items, st), isql => st1 =>
        out_bind(compile_joins(joins, st1), jsql => st2 =>
          out_bind(compile_maybe_pred(" WHERE ", filter, st2), wsql => st3 =>
            out_bind(compile_maybe_pred(" HAVING ", having, st3), hsql => st4 =>
              out_bind(compile_order_clause(order_by, st4), osql => st5 =>
                out_bind(compile_maybe_expr(" LIMIT ", limit, st5), lsql => st6 =>
                  out_bind(compile_maybe_expr(" OFFSET ", offset, st6), fsql => st7 =>
                    Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_alias(from, from_alias) ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ fsql, st7})))))))

def compile_assigns(xs: List<&2, Ast.Assign>, st: St) -> Out:
  match xs:
    case Nil{}: Out{"", st}
    case Con{a, rest}:
      match a:
        case Ast.Assign{col, expr}:
          out_bind(compile_expr(expr, st), s => st1 =>
            out_bind(compile_assigns(rest, st1), tail => st2 =>
              Out{Ast.join_pair(Ast.quote_ident(col) ++ " = " ++ s, ", ", tail), st2}))
        case Ast.AssignSub{col, sub}:
          out_bind(compile_subquery1(sub, st), s => st1 =>
            out_bind(compile_assigns(rest, st1), tail => st2 =>
              Out{Ast.join_pair(Ast.quote_ident(col) ++ " = (" ++ s ++ ")", ", ", tail), st2}))

def compile_insert_source(src: Ast.InsertSource, st: St) -> Out:
  match src:
    case Ast.InsValues{exprs}: out_wrap(compile_exprs(exprs, st), "VALUES (", ")")
    case Ast.InsMultiValues{rows}: out_wrap(compile_expr_rows(rows, st), "VALUES ", "")
    case Ast.InsSelect{sub}: compile_select(sub, st)

def compile_conflict(c: Ast.Conflict, st: St) -> Out:
  match c:
    case Ast.NoConflict{}: Out{"", st}
    case Ast.DoNothing{target}: Out{" ON CONFLICT" ++ Ast.render_conflict_target(target) ++ " DO NOTHING", st}
    case Ast.DoUpdate{target, sets}:
      out_wrap(compile_assigns(sets, st), " ON CONFLICT" ++ Ast.render_conflict_target(target) ++ " DO UPDATE SET ", "")
    case Ast.DoUpdateWhere{target, target_where, sets}:
      out_bind(compile_expr(target_where, st), w_sql => st1 =>
        out_bind(compile_assigns(sets, st1), s_sql => st2 =>
          Out{" ON CONFLICT" ++ Ast.render_conflict_target(target) ++ " WHERE " ++ w_sql ++ " DO UPDATE SET " ++ s_sql, st2}))
    case Ast.DoUpdateSetWhere{target, sets, set_where}:
      out_bind(compile_assigns(sets, st), s_sql => st1 =>
        out_bind(compile_pred(set_where, st1), w_sql => st2 =>
          Out{" ON CONFLICT" ++ Ast.render_conflict_target(target) ++ " DO UPDATE SET " ++ s_sql ++ " WHERE " ++ w_sql, st2}))

def is_with_next(q: Ast.Query) -> Bool:
  match q:
    case Ast.QWithNext{_, _, _}: True{}
    case _: False{}

def with_body_sep(is_next: Bool) -> String:
  match is_next:
    case True{}: ""
    case False{}: " "

def compile_query_st(q: Ast.Query, st: St) -> Out:
  match q:
    case Ast.QSelect{sq}: compile_select(sq, st)
    case Ast.QSelectEx{sq, from_alias, group_by, having}: compile_select_ex(sq, from_alias, group_by, having, st)
    case Ast.QSelectRich{distinct, from, joins, items, filter, group_by, having, order_by, limit, offset}:
      out_bind(compile_rich_items(items, st), isql => st1 =>
        out_bind(compile_from_source(from, st1), fsql => st2 =>
          out_bind(compile_joins(joins, st2), jsql => st3 =>
            out_bind(compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 =>
              out_bind(compile_maybe_pred(" HAVING ", having, st4), hsql => st5 =>
                out_bind(compile_rich_order_clause(order_by, st5), osql => st6 =>
                  out_bind(compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 =>
                    out_bind(compile_maybe_expr(" OFFSET ", offset, st7), offsql => st8 =>
                      Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ offsql, st8}))))))))
    case Ast.QSelectFrom{inner, alias, joins, items, filter, group_by, having, order_by, limit}:
      out_bind(compile_rich_items(items, st), isql => st1 =>
        out_bind(compile_query_st(inner, st1), insql => st2 =>
          out_bind(compile_joins(joins, st2), jsql => st3 =>
            out_bind(compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 =>
              out_bind(compile_maybe_pred(" HAVING ", having, st4), hsql => st5 =>
                out_bind(compile_rich_order_clause(order_by, st5), osql => st6 =>
                  out_bind(compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 =>
                    Out{"SELECT " ++ isql ++ " FROM " ++ Ast.render_alias("(" ++ insql ++ ")", alias) ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7})))))))
    case Ast.QSelectExists{inner, alias}:
      out_bind(compile_query_st(inner, st), s => st1 =>
        Out{"SELECT " ++ Ast.render_alias("EXISTS (" ++ s ++ ")", alias), st1})
    case Ast.QUnion{all, left, right}:
      out_bind(compile_query_st(left, st), ls => st1 =>
        out_bind(compile_query_st(right, st1), rs => st2 => Out{ls ++ Ast.render_union_kw(all) ++ rs, st2}))
    case Ast.QInsert{table, cols, source, conflict, returning}:
      head : String = "INSERT INTO " ++ Ast.quote_ident(table) ++ " (" ++ Ast.join_idents(cols) ++ ") "
      out_bind(compile_insert_source(source, st), src_sql => st1 =>
        out_bind(compile_conflict(conflict, st1), conf_sql => st2 =>
          Out{head ++ src_sql ++ conf_sql ++ Ast.render_returning(returning), st2}))
    case Ast.QInsertQuery{table, cols, source, conflict, returning}:
      head : String = "INSERT INTO " ++ Ast.quote_ident(table) ++ " (" ++ Ast.join_idents(cols) ++ ") "
      out_bind(compile_query_st(source, st), src_sql => st1 =>
        out_bind(compile_conflict(conflict, st1), conf_sql => st2 =>
          out_bind(compile_returning_items(returning, st2), ret_sql => st3 =>
            Out{head ++ src_sql ++ conf_sql ++ ret_sql, st3})))
    case Ast.QInsertValsRet{table, cols, exprs, conflict, returning}:
      head : String = "INSERT INTO " ++ Ast.quote_ident(table) ++ " (" ++ Ast.join_idents(cols) ++ ") VALUES ("
      out_bind(compile_exprs(exprs, st), v_sql => st1 =>
        out_bind(compile_conflict(conflict, st1), conf_sql => st2 =>
          out_bind(compile_returning_items(returning, st2), ret_sql => st3 =>
            Out{head ++ v_sql ++ ")" ++ conf_sql ++ ret_sql, st3})))
    case Ast.QUpdate{table, sets, filter, returning}:
      out_bind(compile_assigns(sets, st), set_sql => st1 =>
        out_bind(compile_maybe_pred(" WHERE ", filter, st1), where_sql => st2 =>
          Out{"UPDATE " ++ Ast.quote_ident(table) ++ " SET " ++ set_sql ++ where_sql ++ Ast.render_returning(returning), st2}))
    case Ast.QUpdateEx{table, alias, sets, filter, returning}:
      out_bind(compile_assigns(sets, st), set_sql => st1 =>
        out_bind(compile_maybe_pred(" WHERE ", filter, st1), where_sql => st2 =>
          out_bind(compile_returning_items(returning, st2), ret_sql => st3 =>
            Out{"UPDATE " ++ Ast.render_alias(Ast.quote_ident(table), alias) ++ " SET " ++ set_sql ++ where_sql ++ ret_sql, st3})))
    case Ast.QDelete{table, filter, returning}:
      out_bind(compile_maybe_pred(" WHERE ", filter, st), where_sql => st1 =>
        Out{"DELETE FROM " ++ Ast.quote_ident(table) ++ where_sql ++ Ast.render_returning(returning), st1})
    case Ast.QWith{name, cte, body}:
      out_bind(compile_select(cte, st), cte_sql => st1 =>
        out_bind(compile_query_st(body, st1), body_sql => st2 =>
          Out{"WITH " ++ Ast.quote_ident(name) ++ " AS (" ++ cte_sql ++ ") " ++ body_sql, st2}))
    case Ast.QWithQuery{name, cte, +body}:
      out_bind(compile_query_st(cte, st), csql => st1 =>
        out_bind(compile_query_st(body, st1), bsql => st2 =>
          Out{"WITH " ++ Ast.quote_ident(name) ++ " AS (" ++ csql ++ ")" ++ with_body_sep(is_with_next(body)) ++ bsql, st2}))
    case Ast.QWithNext{name, cte, +body}:
      out_bind(compile_query_st(cte, st), csql => st1 =>
        out_bind(compile_query_st(body, st1), bsql => st2 =>
          Out{", " ++ Ast.quote_ident(name) ++ " AS (" ++ csql ++ ")" ++ with_body_sep(is_with_next(body)) ++ bsql, st2}))
    case Ast.QRaw{sql, params}:
      Out{sql, st_append_params(params, st)}

def out_to_stmt(o: Out) -> Ast.SqlStmt:
  match o:
    case Out{sql, st}: Ast.SqlStmt{sql, st_params(st)}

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

def par_compile_all(qs: List<&2, Ast.Query>) -> List<&2, Ast.SqlStmt>:
  Par.par_batch(
    ~Ast.Query,
    ~List<&2, Ast.SqlStmt>,
    ~xs => compile_all(xs),
    ~a => b => List.append(&2, Ast.SqlStmt, a, b),
    4n,
    qs
  )
