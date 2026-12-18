import Base
import ./compiler/ast.bend as Ast
import ./compiler/compile.bend as Compile
import ./compiler/ddl.bend as Ddl
import ./compiler/diff.bend as Diff
import ./compiler/migrate.bend as Mig
import ./compiler/spec.bend as Spec
import ./orm.bend as Orm
import ./LAWS.bend as Laws

def Laws.init_wf(): {==}
def Laws.quote_ident_prefixed(name): {==}
def Laws.quote_lit_prefixed(s): {==}
def Laws.injection_isolated_in_param(): {==}
def Laws.ident_doubles_quotes(): {==}
def Laws.empty_in_is_false(): {==}
def Laws.create_table_strict_sql(): {==}
def Laws.create_partial_index_sql(): {==}
def Laws.migration_filename_format(): {==}
def Laws.migration_filename_hyphen_format(): {==}
def Laws.create_trigger_raise_sql(): {==}
def Laws.create_trigger_after_update_of_sql(): {==}
def Laws.drop_trigger_sql(): {==}
def Laws.create_key_expr_index_sql(): {==}
def Laws.wrangler_ledger_ddl_sql(): {==}
def Laws.wrangler_record_migration_sql(): {==}
def Laws.nullif_and_upsert_sql(): {==}
def Laws.diff_empty_schema_empty(hints, ver, name): {==}
def Laws.diff_same_schema_empty(): {==}
def Laws.diff_drop_flagged_destructive(): {==}
def Laws.diff_rename_hint_safe(): {==}

def Laws.push_preserves_wf(st, v, h):
  match st:
    case Compile.St{+next, rev}:
      %h : {Succ{next} == Succ{_} : Nat}
      {==}

def Laws.push_val_preserves_wf(st, v, h):
  match st:
    case Compile.St{next, rev}:
      %h : {Succ{next} == Succ{_} : Nat}
      {==}

def Laws.append_params_preserves_wf(vals, st, h):
  match vals:
    case Nil{}: h
    case Con{v, rest}:
      Laws.append_params_preserves_wf(rest, Compile.st_push_val(st, v), Laws.push_val_preserves_wf(st, v, h))

def Laws.out_wrap_preserves_wf(o, pre, post, h):
  match o:
    case Compile.Out{s, st}: h

def Laws.out_bind_preserves_wf(o, f, ho, hf):
  match o:
    case Compile.Out{s, st}:
      hf(s, st, ho)

def Laws.vals_preserves_wf(vals, st, h):
  match vals:
    case Nil{}: h
    case Con{v, rest}:
      Laws.out_bind_preserves_wf(Compile.st_push(st, v), s => st1 => Compile.out_bind(Compile.compile_vals(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}), Laws.push_preserves_wf(st, v, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_vals(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}, Laws.vals_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.in_vals_preserves_wf(neg, lhs, vals, st, h):
  match vals:
    case Nil{}: h
    case Con{v, rest}:
      Laws.out_wrap_preserves_wf(Compile.compile_vals(Con{v, rest}, st), "(" ++ lhs ++ Compile.render_in_op(neg), "))", Laws.vals_preserves_wf(Con{v, rest}, st, h))

def Laws.expr_preserves_wf(e, st, h):
  match e:
    case Ast.EParam{v}: Laws.push_preserves_wf(st, v, h)
    case Ast.ECol{_}: h
    case Ast.EQual{_, _}: h
    case Ast.EExcluded{_}: h
    case Ast.ENew{_}: h
    case Ast.EOld{_}: h
    case Ast.ERaise{_}: h
    case Ast.ELitNull{}: h
    case Ast.ELitText{_}: h
    case Ast.ELitNat{_}: h
    case Ast.ELitInt{_, _}: h
    case Ast.EBin{op, left, right}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(left, st), ls => st1 => Compile.out_bind(Compile.compile_expr(right, st1), rs => st2 => Compile.Out{"(" ++ ls ++ Compile.render_op(op) ++ rs ++ ")", st2}), Laws.expr_preserves_wf(left, st, h), ls => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(right, st1), rs => st2 => Compile.Out{"(" ++ ls ++ Compile.render_op(op) ++ rs ++ ")", st2}, Laws.expr_preserves_wf(right, st1, h1), rs => st2 => h2 => h2))
    case Ast.ENot{inner}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "(NOT ", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EBetween{inner, low, high}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), se => st1 => Compile.out_bind(Compile.compile_expr(low, st1), slo => st2 => Compile.out_bind(Compile.compile_expr(high, st2), shi => st3 => Compile.Out{"(" ++ se ++ " BETWEEN " ++ slo ++ " AND " ++ shi ++ ")", st3})), Laws.expr_preserves_wf(inner, st, h), se => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(low, st1), slo => st2 => Compile.out_bind(Compile.compile_expr(high, st2), shi => st3 => Compile.Out{"(" ++ se ++ " BETWEEN " ++ slo ++ " AND " ++ shi ++ ")", st3}), Laws.expr_preserves_wf(low, st1, h1), slo => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_expr(high, st2), shi => st3 => Compile.Out{"(" ++ se ++ " BETWEEN " ++ slo ++ " AND " ++ shi ++ ")", st3}, Laws.expr_preserves_wf(high, st2, h2), shi => st3 => h3 => h3)))
    case Ast.EIsNull{inner}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "(", " IS NULL)", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EIsNotNull{inner}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "(", " IS NOT NULL)", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EIn{inner, vals}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), lhs => st1 => Compile.compile_in_vals(False{}, lhs, vals, st1), Laws.expr_preserves_wf(inner, st, h), lhs => st1 => h1 => Laws.in_vals_preserves_wf(False{}, lhs, vals, st1, h1))
    case Ast.ENotIn{inner, vals}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), lhs => st1 => Compile.compile_in_vals(True{}, lhs, vals, st1), Laws.expr_preserves_wf(inner, st, h), lhs => st1 => h1 => Laws.in_vals_preserves_wf(True{}, lhs, vals, st1, h1))
    case Ast.EInLit{inner, lits}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), lhs => st1 => Compile.Out{Compile.render_in_lits(False{}, lhs, lits), st1}, Laws.expr_preserves_wf(inner, st, h), lhs => st1 => h1 => h1)
    case Ast.ENotInLit{inner, lits}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), lhs => st1 => Compile.Out{Compile.render_in_lits(True{}, lhs, lits), st1}, Laws.expr_preserves_wf(inner, st, h), lhs => st1 => h1 => h1)
    case Ast.ECoalesce{a, b}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(a, st), sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}), Laws.expr_preserves_wf(a, st, h), sa => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}, Laws.expr_preserves_wf(b, st1, h1), sb => st2 => h2 => h2))
    case Ast.ENullIf{a, b}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(a, st), sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"NULLIF(" ++ sa ++ ", " ++ sb ++ ")", st2}), Laws.expr_preserves_wf(a, st, h), sa => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"NULLIF(" ++ sa ++ ", " ++ sb ++ ")", st2}, Laws.expr_preserves_wf(b, st1, h1), sb => st2 => h2 => h2))
    case Ast.EMax{a, b}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(a, st), sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"MAX(" ++ sa ++ ", " ++ sb ++ ")", st2}), Laws.expr_preserves_wf(a, st, h), sa => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"MAX(" ++ sa ++ ", " ++ sb ++ ")", st2}, Laws.expr_preserves_wf(b, st1, h1), sb => st2 => h2 => h2))
    case Ast.EMin{a, b}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(a, st), sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"MIN(" ++ sa ++ ", " ++ sb ++ ")", st2}), Laws.expr_preserves_wf(a, st, h), sa => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"MIN(" ++ sa ++ ", " ++ sb ++ ")", st2}, Laws.expr_preserves_wf(b, st1, h1), sb => st2 => h2 => h2))
    case Ast.ESum{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "SUM(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EAvg{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "AVG(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ECount{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "COUNT(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ECountDistinct{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "COUNT(DISTINCT ", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ECountAll{}: h
    case Ast.ELength{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "length(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ELower{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "lower(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EUpper{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "upper(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ECase{cond, then_e, else_e}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(cond, st), sc => st1 => Compile.out_bind(Compile.compile_expr(then_e, st1), st_sql => st2 => Compile.out_bind(Compile.compile_expr(else_e, st2), se => st3 => Compile.Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " ELSE " ++ se ++ " END)", st3})), Laws.expr_preserves_wf(cond, st, h), sc => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(then_e, st1), st_sql => st2 => Compile.out_bind(Compile.compile_expr(else_e, st2), se => st3 => Compile.Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " ELSE " ++ se ++ " END)", st3}), Laws.expr_preserves_wf(then_e, st1, h1), st_sql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_expr(else_e, st2), se => st3 => Compile.Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " ELSE " ++ se ++ " END)", st3}, Laws.expr_preserves_wf(else_e, st2, h2), se => st3 => h3 => h3)))
    case Ast.ECast{inner, ct}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "CAST(", " AS " ++ Compile.render_cast_type(ct) ++ ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EJsonValid{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "json_valid(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EJsonExtract{doc, path}: Laws.out_wrap_preserves_wf(Compile.compile_expr(doc, st), "json_extract(", ", " ++ Compile.quote_lit(path) ++ ")", Laws.expr_preserves_wf(doc, st, h))

def Laws.maybe_expr_preserves_wf(pre, m, st, h):
  match m:
    case None{}: h
    case Some{e}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(e, st), pre, "", Laws.expr_preserves_wf(e, st, h))

def Laws.exprs_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{e, rest}:
      Laws.out_bind_preserves_wf(
        Compile.compile_expr(e, st),
        s => st1 => Compile.out_bind(Compile.compile_exprs(rest, st1), tail => st2 =>
          Compile.Out{Compile.join_pair(s, ", ", tail), st2}),
        Laws.expr_preserves_wf(e, st, h),
        s => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_exprs(rest, st1),
            tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2},
            Laws.exprs_preserves_wf(rest, st1, h1),
            tail => st2 => h2 => h2))

def Laws.expr_rows_preserves_wf(rows, st, h):
  match rows:
    case Nil{}: h
    case Con{row, rest}:
      Laws.out_bind_preserves_wf(Compile.compile_exprs(row, st), s => st1 => Compile.out_bind(Compile.compile_expr_rows(rest, st1), tail => st2 => Compile.Out{Compile.join_pair("(" ++ s ++ ")", ", ", tail), st2}), Laws.exprs_preserves_wf(row, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr_rows(rest, st1), tail => st2 => Compile.Out{Compile.join_pair("(" ++ s ++ ")", ", ", tail), st2}, Laws.expr_rows_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.joins_preserves_wf(js, st, h):
  match js:
    case Nil{}: h
    case Con{j, rest}:
      match j:
        case Ast.Join{kind, table, on}:
          Laws.out_bind_preserves_wf(Compile.compile_expr(on, st), on_sql => st1 => Compile.out_bind(Compile.compile_joins(rest, st1), tail => st2 => Compile.Out{Compile.render_join_kind(kind) ++ Compile.quote_ident(table) ++ " ON " ++ on_sql ++ tail, st2}), Laws.expr_preserves_wf(on, st, h), on_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_joins(rest, st1), tail => st2 => Compile.Out{Compile.render_join_kind(kind) ++ Compile.quote_ident(table) ++ " ON " ++ on_sql ++ tail, st2}, Laws.joins_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))
        case Ast.JoinAlias{kind, table, alias, on}:
          Laws.out_bind_preserves_wf(Compile.compile_expr(on, st), on_sql => st1 => Compile.out_bind(Compile.compile_joins(rest, st1), tail => st2 => Compile.Out{Compile.render_join_kind(kind) ++ Compile.quote_ident(table) ++ " AS " ++ Compile.quote_ident(alias) ++ " ON " ++ on_sql ++ tail, st2}), Laws.expr_preserves_wf(on, st, h), on_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_joins(rest, st1), tail => st2 => Compile.Out{Compile.render_join_kind(kind) ++ Compile.quote_ident(table) ++ " AS " ++ Compile.quote_ident(alias) ++ " ON " ++ on_sql ++ tail, st2}, Laws.joins_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.select_items_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{item, rest}:
      match item:
        case Ast.SelItem{expr, alias}:
          Laws.out_bind_preserves_wf(
            Compile.compile_expr(expr, st),
            s => st1 => Compile.out_bind(Compile.compile_select_items(rest, st1), tail => st2 =>
              Compile.Out{Compile.join_pair(Compile.render_alias(s, alias), ", ", tail), st2}),
            Laws.expr_preserves_wf(expr, st, h),
            s => st1 => h1 =>
              Laws.out_bind_preserves_wf(
                Compile.compile_select_items(rest, st1),
                tail => st2 => Compile.Out{Compile.join_pair(Compile.render_alias(s, alias), ", ", tail), st2},
                Laws.select_items_preserves_wf(rest, st1, h1),
                tail => st2 => h2 => h2))

def Laws.subquery_preserves_wf(sq, st, h):
  match sq:
    case Ast.SubQuery{from, items, filter, order_by, limit}:
      Laws.out_bind_preserves_wf(
        Compile.compile_select_items(items, st),
        item_sql => st1 =>
          Compile.out_bind(Compile.compile_maybe_expr(" WHERE ", filter, st1), where_sql => st2 =>
            Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st2), limit_sql => st3 =>
              Compile.Out{"SELECT " ++ item_sql ++ Compile.render_from_clause(from) ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql, st3})),
        Laws.select_items_preserves_wf(items, st, h),
        item_sql => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_maybe_expr(" WHERE ", filter, st1),
            where_sql => st2 =>
              Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st2), limit_sql => st3 =>
                Compile.Out{"SELECT " ++ item_sql ++ Compile.render_from_clause(from) ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql, st3}),
            Laws.maybe_expr_preserves_wf(" WHERE ", filter, st1, h1),
            where_sql => st2 => h2 =>
              Laws.out_bind_preserves_wf(
                Compile.compile_maybe_expr(" LIMIT ", limit, st2),
                limit_sql => st3 =>
                  Compile.Out{"SELECT " ++ item_sql ++ Compile.render_from_clause(from) ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql, st3},
                Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st2, h2),
                limit_sql => st3 => h3 => h3)))

def Laws.pred_preserves_wf(p, st, h):
  match p:
    case Ast.PExpr{e}:
      Laws.expr_preserves_wf(e, st, h)
    case Ast.PAnd{left, right}:
      Laws.out_bind_preserves_wf(
        Compile.compile_pred(left, st),
        ls => st1 => Compile.out_bind(Compile.compile_pred(right, st1), rs => st2 =>
          Compile.Out{"(" ++ ls ++ " AND " ++ rs ++ ")", st2}),
        Laws.pred_preserves_wf(left, st, h),
        ls => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_pred(right, st1),
            rs => st2 => Compile.Out{"(" ++ ls ++ " AND " ++ rs ++ ")", st2},
            Laws.pred_preserves_wf(right, st1, h1),
            rs => st2 => h2 => h2))
    case Ast.POr{left, right}:
      Laws.out_bind_preserves_wf(
        Compile.compile_pred(left, st),
        ls => st1 => Compile.out_bind(Compile.compile_pred(right, st1), rs => st2 =>
          Compile.Out{"(" ++ ls ++ " OR " ++ rs ++ ")", st2}),
        Laws.pred_preserves_wf(left, st, h),
        ls => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_pred(right, st1),
            rs => st2 => Compile.Out{"(" ++ ls ++ " OR " ++ rs ++ ")", st2},
            Laws.pred_preserves_wf(right, st1, h1),
            rs => st2 => h2 => h2))
    case Ast.PSubCmp{op, sub, rhs}:
      Laws.out_bind_preserves_wf(
        Compile.compile_subquery(sub, st),
        sub_sql => st1 => Compile.out_bind(Compile.compile_expr(rhs, st1), rhs_sql => st2 =>
          Compile.Out{"((" ++ sub_sql ++ ")" ++ Compile.render_op(op) ++ rhs_sql ++ ")", st2}),
        Laws.subquery_preserves_wf(sub, st, h),
        sub_sql => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_expr(rhs, st1),
            rhs_sql => st2 => Compile.Out{"((" ++ sub_sql ++ ")" ++ Compile.render_op(op) ++ rhs_sql ++ ")", st2},
            Laws.expr_preserves_wf(rhs, st1, h1),
            rhs_sql => st2 => h2 => h2))
    case Ast.PTupleEq{cols, sub}:
      Laws.out_wrap_preserves_wf(Compile.compile_subquery(sub, st), "((" ++ Compile.join_idents(cols) ++ ") = (", "))", Laws.subquery_preserves_wf(sub, st, h))
    case Ast.PExists{sub}:
      Laws.out_wrap_preserves_wf(Compile.compile_subquery(sub, st), "EXISTS (", ")", Laws.subquery_preserves_wf(sub, st, h))
    case Ast.PNotExists{sub}:
      Laws.out_wrap_preserves_wf(Compile.compile_subquery(sub, st), "NOT EXISTS (", ")", Laws.subquery_preserves_wf(sub, st, h))

def Laws.maybe_pred_preserves_wf(pre, mp, st, h):
  match mp:
    case None{}: h
    case Some{p}:
      Laws.out_wrap_preserves_wf(Compile.compile_pred(p, st), pre, "", Laws.pred_preserves_wf(p, st, h))

def Laws.select_preserves_wf(sq, st, h):
  match sq:
    case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
      Laws.out_bind_preserves_wf(Compile.compile_select_items(items, st), item_sql => st1 => Compile.out_bind(Compile.compile_joins(joins, st1), join_sql => st2 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5})))), Laws.select_items_preserves_wf(items, st, h), item_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_joins(joins, st1), join_sql => st2 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5}))), Laws.joins_preserves_wf(joins, st1, h1), join_sql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5})), Laws.maybe_pred_preserves_wf(" WHERE ", filter, st2, h2), where_sql => st3 => h3 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5}), Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st3, h3), limit_sql => st4 => h4 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5}, Laws.maybe_expr_preserves_wf(" OFFSET ", offset, st4, h4), offset_sql => st5 => h5 => h5)))))

def Laws.select_ex_preserves_wf(sq, fa, gb, hv, st, h):
  match sq:
    case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
      Laws.out_bind_preserves_wf(Compile.compile_select_items(items, st), item_sql => st1 => Compile.out_bind(Compile.compile_joins(joins, st1), join_sql => st2 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", hv, st3), having_sql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st4), limit_sql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), offset_sql => st6 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_alias(from, fa) ++ join_sql ++ where_sql ++ Compile.render_group_clause(gb) ++ having_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st6}))))), Laws.select_items_preserves_wf(items, st, h), item_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_joins(joins, st1), join_sql => st2 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", hv, st3), having_sql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st4), limit_sql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), offset_sql => st6 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_alias(from, fa) ++ join_sql ++ where_sql ++ Compile.render_group_clause(gb) ++ having_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st6})))), Laws.joins_preserves_wf(joins, st1, h1), join_sql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", hv, st3), having_sql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st4), limit_sql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), offset_sql => st6 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_alias(from, fa) ++ join_sql ++ where_sql ++ Compile.render_group_clause(gb) ++ having_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st6}))), Laws.maybe_pred_preserves_wf(" WHERE ", filter, st2, h2), where_sql => st3 => h3 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" HAVING ", hv, st3), having_sql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st4), limit_sql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), offset_sql => st6 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_alias(from, fa) ++ join_sql ++ where_sql ++ Compile.render_group_clause(gb) ++ having_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st6})), Laws.maybe_pred_preserves_wf(" HAVING ", hv, st3, h3), having_sql => st4 => h4 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" LIMIT ", limit, st4), limit_sql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), offset_sql => st6 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_alias(from, fa) ++ join_sql ++ where_sql ++ Compile.render_group_clause(gb) ++ having_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st6}), Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st4, h4), limit_sql => st5 => h5 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" OFFSET ", offset, st5), offset_sql => st6 => Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_alias(from, fa) ++ join_sql ++ where_sql ++ Compile.render_group_clause(gb) ++ having_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st6}, Laws.maybe_expr_preserves_wf(" OFFSET ", offset, st5, h5), offset_sql => st6 => h6 => h6))))))

def Laws.assigns_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{a, rest}:
      match a:
        case Ast.Assign{col, expr}:
          Laws.out_bind_preserves_wf(
            Compile.compile_expr(expr, st),
            s => st1 => Compile.out_bind(Compile.compile_assigns(rest, st1), tail => st2 =>
              Compile.Out{Compile.join_pair(Compile.quote_ident(col) ++ " = " ++ s, ", ", tail), st2}),
            Laws.expr_preserves_wf(expr, st, h),
            s => st1 => h1 =>
              Laws.out_bind_preserves_wf(
                Compile.compile_assigns(rest, st1),
                tail => st2 => Compile.Out{Compile.join_pair(Compile.quote_ident(col) ++ " = " ++ s, ", ", tail), st2},
                Laws.assigns_preserves_wf(rest, st1, h1),
                tail => st2 => h2 => h2))

def Laws.insert_source_preserves_wf(src, st, h):
  match src:
    case Ast.InsValues{exprs}: Laws.out_wrap_preserves_wf(Compile.compile_exprs(exprs, st), "VALUES (", ")", Laws.exprs_preserves_wf(exprs, st, h))
    case Ast.InsMultiValues{rows}: Laws.out_wrap_preserves_wf(Compile.compile_expr_rows(rows, st), "VALUES ", "", Laws.expr_rows_preserves_wf(rows, st, h))
    case Ast.InsSelect{sub}: Laws.select_preserves_wf(sub, st, h)

def Laws.conflict_preserves_wf(c, st, h):
  match c:
    case Ast.NoConflict{}: h
    case Ast.DoNothing{_}: h
    case Ast.DoUpdate{target, sets}:
      Laws.out_wrap_preserves_wf(Compile.compile_assigns(sets, st), " ON CONFLICT" ++ Compile.render_conflict_target(target) ++ " DO UPDATE SET ", "", Laws.assigns_preserves_wf(sets, st, h))
    case Ast.DoUpdateWhere{target, target_where, sets}:
      Laws.out_bind_preserves_wf(Compile.compile_expr(target_where, st), w_sql => st1 => Compile.out_bind(Compile.compile_assigns(sets, st1), s_sql => st2 => Compile.Out{" ON CONFLICT" ++ Compile.render_conflict_target(target) ++ " WHERE " ++ w_sql ++ " DO UPDATE SET " ++ s_sql, st2}), Laws.expr_preserves_wf(target_where, st, h), w_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_assigns(sets, st1), s_sql => st2 => Compile.Out{" ON CONFLICT" ++ Compile.render_conflict_target(target) ++ " WHERE " ++ w_sql ++ " DO UPDATE SET " ++ s_sql, st2}, Laws.assigns_preserves_wf(sets, st1, h1), s_sql => st2 => h2 => h2))

def Laws.query_preserves_wf(q, st, h):
  match q:
    case Ast.QSelect{sq}: Laws.select_preserves_wf(sq, st, h)
    case Ast.QSelectEx{sq, fa, gb, hv}: Laws.select_ex_preserves_wf(sq, fa, gb, hv, st, h)
    case Ast.QUnion{all, left, right}:
      Laws.out_bind_preserves_wf(Compile.compile_query_st(left, st), ls => st1 => Compile.out_bind(Compile.compile_query_st(right, st1), rs => st2 => Compile.Out{ls ++ Compile.render_union_kw(all) ++ rs, st2}), Laws.query_preserves_wf(left, st, h), ls => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_query_st(right, st1), rs => st2 => Compile.Out{ls ++ Compile.render_union_kw(all) ++ rs, st2}, Laws.query_preserves_wf(right, st1, h1), rs => st2 => h2 => h2))
    case Ast.QInsert{table, cols, source, conflict, returning}:
      head : String = "INSERT INTO " ++ Compile.quote_ident(table) ++ " (" ++ Compile.join_idents(cols) ++ ") "
      Laws.out_bind_preserves_wf(
        Compile.compile_insert_source(source, st),
        src_sql => st1 => Compile.out_bind(Compile.compile_conflict(conflict, st1), conf_sql => st2 =>
          Compile.Out{head ++ src_sql ++ conf_sql ++ Compile.render_returning(returning), st2}),
        Laws.insert_source_preserves_wf(source, st, h),
        src_sql => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_conflict(conflict, st1),
            conf_sql => st2 => Compile.Out{head ++ src_sql ++ conf_sql ++ Compile.render_returning(returning), st2},
            Laws.conflict_preserves_wf(conflict, st1, h1),
            conf_sql => st2 => h2 => h2))
    case Ast.QUpdate{table, sets, filter, returning}:
      Laws.out_bind_preserves_wf(
        Compile.compile_assigns(sets, st),
        set_sql => st1 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st1), where_sql => st2 =>
          Compile.Out{"UPDATE " ++ Compile.quote_ident(table) ++ " SET " ++ set_sql ++ where_sql ++ Compile.render_returning(returning), st2}),
        Laws.assigns_preserves_wf(sets, st, h),
        set_sql => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_maybe_pred(" WHERE ", filter, st1),
            where_sql => st2 => Compile.Out{"UPDATE " ++ Compile.quote_ident(table) ++ " SET " ++ set_sql ++ where_sql ++ Compile.render_returning(returning), st2},
            Laws.maybe_pred_preserves_wf(" WHERE ", filter, st1, h1),
            where_sql => st2 => h2 => h2))
    case Ast.QDelete{table, filter, returning}:
      Laws.out_bind_preserves_wf(
        Compile.compile_maybe_pred(" WHERE ", filter, st),
        where_sql => st1 => Compile.Out{"DELETE FROM " ++ Compile.quote_ident(table) ++ where_sql ++ Compile.render_returning(returning), st1},
        Laws.maybe_pred_preserves_wf(" WHERE ", filter, st, h),
        where_sql => st1 => h1 => h1)
    case Ast.QWith{name, cte, body}:
      Laws.out_bind_preserves_wf(
        Compile.compile_select(cte, st),
        cte_sql => st1 => Compile.out_bind(Compile.compile_query_st(body, st1), body_sql => st2 =>
          Compile.Out{"WITH " ++ Compile.quote_ident(name) ++ " AS (" ++ cte_sql ++ ") " ++ body_sql, st2}),
        Laws.select_preserves_wf(cte, st, h),
        cte_sql => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_query_st(body, st1),
            body_sql => st2 => Compile.Out{"WITH " ++ Compile.quote_ident(name) ++ " AS (" ++ cte_sql ++ ") " ++ body_sql, st2},
            Laws.query_preserves_wf(body, st1, h1),
            body_sql => st2 => h2 => h2))
    case Ast.QRaw{_, params}:
      Laws.append_params_preserves_wf(params, st, h)

def Laws.compile_all_length(qs):
  match qs:
    case Nil{}: {==}
    case Con{_, rest}:
      Equal.cong(Nat, Nat, n => Succ{n},
        List.length(&2, Ast.SqlStmt, Compile.compile_all(rest)),
        List.length(&2, Ast.Query, rest),
        Laws.compile_all_length(rest))

def Laws.col_constraint_preserves_wf(c, st, h):
  match c:
    case Ddl.CNotNull{}: h
    case Ddl.CPrimaryKey{}: h
    case Ddl.CPrimaryKeyAutoincrement{}: h
    case Ddl.CUnique{}: h
    case Ddl.CDefault{_}: h
    case Ddl.CReferences{_, _, _, _}: h
    case Ddl.CCheck{expr}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(expr, st), "CHECK (", ")", Laws.expr_preserves_wf(expr, st, h))

def Laws.col_constraints_preserves_wf(cs, st, h):
  match cs:
    case Nil{}: h
    case Con{c, rest}:
      Laws.out_bind_preserves_wf(Ddl.compile_col_constraint(c, st),
        s => st1 => Compile.out_bind(Ddl.compile_col_constraints(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, " ", tail), st2}),
        Laws.col_constraint_preserves_wf(c, st, h),
        s => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_col_constraints(rest, st1),
          tail => st2 => Compile.Out{Compile.join_pair(s, " ", tail), st2},
          Laws.col_constraints_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.col_def_preserves_wf(cd, st, h):
  match cd:
    case Ddl.ColDef{name, col_type, constraints}:
      head : String = Compile.quote_ident(name) ++ " " ++ Ddl.render_col_type(col_type)
      Laws.out_bind_preserves_wf(Ddl.compile_col_constraints(constraints, st),
        csql => st1 => Compile.Out{Compile.join_pair(head, " ", csql), st1},
        Laws.col_constraints_preserves_wf(constraints, st, h), csql => st1 => h1 => h1)

def Laws.col_defs_preserves_wf(cds, st, h):
  match cds:
    case Nil{}: h
    case Con{cd, rest}:
      Laws.out_bind_preserves_wf(Ddl.compile_col_def(cd, st),
        s => st1 => Compile.out_bind(Ddl.compile_col_defs(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}),
        Laws.col_def_preserves_wf(cd, st, h),
        s => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_col_defs(rest, st1),
          tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2},
          Laws.col_defs_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.table_constraint_preserves_wf(tc, st, h):
  match tc:
    case Ddl.TcPrimaryKey{_}: h
    case Ddl.TcUnique{_}: h
    case Ddl.TcForeignKey{_, _, _, _, _}: h
    case Ddl.TcCheck{expr}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(expr, st), "CHECK (", ")", Laws.expr_preserves_wf(expr, st, h))

def Laws.table_constraints_preserves_wf(tcs, st, h):
  match tcs:
    case Nil{}: h
    case Con{tc, rest}:
      Laws.out_bind_preserves_wf(Ddl.compile_table_constraint(tc, st),
        s => st1 => Compile.out_bind(Ddl.compile_table_constraints(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}),
        Laws.table_constraint_preserves_wf(tc, st, h),
        s => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_table_constraints(rest, st1),
          tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2},
          Laws.table_constraints_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.index_key_preserves_wf(k, st, h):
  match k:
    case Ddl.IxCol{_, _}: h
    case Ddl.IxExpr{expr, dir}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(expr, st), "", Ddl.render_opt_dir(dir), Laws.expr_preserves_wf(expr, st, h))

def Laws.index_keys_preserves_wf(ks, st, h):
  match ks:
    case Nil{}: h
    case Con{k, rest}:
      Laws.out_bind_preserves_wf(Ddl.compile_index_key(k, st), s => st1 => Compile.out_bind(Ddl.compile_index_keys(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}), Laws.index_key_preserves_wf(k, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_index_keys(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}, Laws.index_keys_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.trigger_stmt_preserves_wf(ts, st, h):
  match ts:
    case Ddl.TrigQuery{q}: Laws.query_preserves_wf(q, st, h)
    case Ddl.TrigRaise{_}: h

def Laws.trigger_body_preserves_wf(stmts, st, h):
  match stmts:
    case Nil{}: h
    case Con{s, rest}:
      Laws.out_bind_preserves_wf(Ddl.compile_trigger_stmt(s, st), s_sql => st1 => Compile.out_bind(Ddl.compile_trigger_body(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s_sql ++ ";", " ", tail), st2}), Laws.trigger_stmt_preserves_wf(s, st, h), s_sql => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_trigger_body(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s_sql ++ ";", " ", tail), st2}, Laws.trigger_body_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.ddl_preserves_wf(d, st, h):
  match d:
    case Ddl.CreateTable{if_not_exists, name, cols, constraints, strict}:
      Laws.out_bind_preserves_wf(Ddl.compile_col_defs(cols, st), col_sql => st1 => Compile.out_bind(Ddl.compile_table_constraints(constraints, st1), tc_sql => st2 => Compile.Out{"CREATE TABLE " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " (" ++ Compile.join_pair(col_sql, ", ", tc_sql) ++ ")" ++ Ddl.render_strict(strict), st2}), Laws.col_defs_preserves_wf(cols, st, h), col_sql => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_table_constraints(constraints, st1), tc_sql => st2 => Compile.Out{"CREATE TABLE " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " (" ++ Compile.join_pair(col_sql, ", ", tc_sql) ++ ")" ++ Ddl.render_strict(strict), st2}, Laws.table_constraints_preserves_wf(constraints, st1, h1), tc_sql => st2 => h2 => h2))
    case Ddl.CreateIndex{unique, if_not_exists, name, table, keys, where_pred}:
      Laws.out_bind_preserves_wf(Ddl.compile_index_keys(keys, st), keys_sql => st1 => Compile.out_bind(Compile.compile_maybe_expr(" WHERE ", where_pred, st1), where_sql => st2 => Compile.Out{"CREATE " ++ Ddl.render_unique_kw(unique) ++ "INDEX " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " ON " ++ Compile.quote_ident(table) ++ " (" ++ keys_sql ++ ")" ++ where_sql, st2}), Laws.index_keys_preserves_wf(keys, st, h), keys_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" WHERE ", where_pred, st1), where_sql => st2 => Compile.Out{"CREATE " ++ Ddl.render_unique_kw(unique) ++ "INDEX " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " ON " ++ Compile.quote_ident(table) ++ " (" ++ keys_sql ++ ")" ++ where_sql, st2}, Laws.maybe_expr_preserves_wf(" WHERE ", where_pred, st1, h1), where_sql => st2 => h2 => h2))
    case Ddl.CreateTrigger{if_not_exists, name, timing, event, table, when_pred, body}:
      Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" WHEN ", when_pred, st), when_sql => st1 => Compile.out_bind(Ddl.compile_trigger_body(body, st1), body_sql => st2 => Compile.Out{"CREATE TRIGGER " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " " ++ Ddl.render_trigger_timing(timing) ++ " " ++ Ddl.render_trigger_event(event) ++ " ON " ++ Compile.quote_ident(table) ++ " FOR EACH ROW" ++ when_sql ++ " BEGIN " ++ body_sql ++ " END", st2}), Laws.maybe_expr_preserves_wf(" WHEN ", when_pred, st, h), when_sql => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_trigger_body(body, st1), body_sql => st2 => Compile.Out{"CREATE TRIGGER " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " " ++ Ddl.render_trigger_timing(timing) ++ " " ++ Ddl.render_trigger_event(event) ++ " ON " ++ Compile.quote_ident(table) ++ " FOR EACH ROW" ++ when_sql ++ " BEGIN " ++ body_sql ++ " END", st2}, Laws.trigger_body_preserves_wf(body, st1, h1), body_sql => st2 => h2 => h2))
    case Ddl.AlterAddColumn{table, col}:
      Laws.out_bind_preserves_wf(Ddl.compile_col_def(col, st), col_sql => st1 => Compile.Out{"ALTER TABLE " ++ Compile.quote_ident(table) ++ " ADD COLUMN " ++ col_sql, st1}, Laws.col_def_preserves_wf(col, st, h), col_sql => st1 => h1 => h1)
    case Ddl.AlterRenameTable{_, _}: h
    case Ddl.AlterRenameColumn{_, _, _}: h
    case Ddl.DropTable{_, _}: h
    case Ddl.DropIndex{_, _}: h
    case Ddl.DropTrigger{_, _}: h

def Laws.ledger_init_preserves_wf(cfg, st, h):
  Laws.ddl_preserves_wf(Mig.ledger_init_ddl_for(cfg), st, h)

def Laws.list_applied_preserves_wf(cfg, st, h):
  Laws.query_preserves_wf(Mig.list_applied_query_for(cfg), st, h)

def Laws.record_migration_preserves_wf(cfg, m, ts, st, h):
  Laws.query_preserves_wf(Mig.record_migration_query_for(cfg, m, ts), st, h)

def Laws.migration_step_preserves_wf(s, st, h):
  match s:
    case Mig.MStepDdl{d}: Laws.ddl_preserves_wf(d, st, h)
    case Mig.MStepQuery{q}: Laws.query_preserves_wf(q, st, h)

def Laws.compile_steps_length(xs):
  match xs:
    case Nil{}: {==}
    case Con{_, rest}:
      Equal.cong(Nat, Nat, n => Succ{n},
        List.length(&2, Ast.SqlStmt, Mig.compile_steps(rest)),
        List.length(&2, Mig.MigrationStep, rest),
        Laws.compile_steps_length(rest))

def Laws.text_handle_matches_ddl(ts, c):
  match c:
    case Spec.ColSpec{_, _, _}: {==}

def Laws.nat_handle_matches_ddl(ts, c):
  match c:
    case Spec.ColSpec{_, _, _}: {==}

def Laws.u32_handle_matches_ddl(ts, c):
  match c:
    case Spec.ColSpec{_, _, _}: {==}

def Laws.bool_handle_matches_ddl(ts, c):
  match c:
    case Spec.ColSpec{_, _, _}: {==}

def Laws.table_handle_matches_spec(ts):
  match ts:
    case Spec.TableSpec{_, _, _, _, _}: {==}

def Laws.steps_preserve_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{s, rest}:
      Laws.steps_preserve_wf(rest, Compile.out_st(Mig.compile_step_st(s, st)), Laws.migration_step_preserves_wf(s, st, h))

def Laws.schema_migration_preserves_wf(s, ine, ver, name):
  Laws.steps_preserve_wf(Mig.migration_steps(Spec.schema_to_migration(ver, name, ine, s)), Compile.st_init(), Laws.init_wf())

def Laws.diff_migration_preserves_wf(prev, next, hints, ver, name):
  Laws.steps_preserve_wf(Mig.migration_steps(Diff.diff_migration(prev, next, hints, ver, name)), Compile.st_init(), Laws.init_wf())
