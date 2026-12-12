import Base
import ./compiler/ast.bend as Ast
import ./compiler/compile.bend as Compile
import ./orm.bend as Orm
import ./LAWS.bend as Laws

def Laws.init_wf():
  {==}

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
      Laws.out_bind_preserves_wf(
        Compile.st_push(st, v),
        s => st1 => Compile.out_bind(Compile.compile_vals(rest, st1), tail => st2 =>
          Compile.Out{Compile.join_pair(s, ", ", tail), st2}),
        Laws.push_preserves_wf(st, v, h),
        s => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_vals(rest, st1),
            tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2},
            Laws.vals_preserves_wf(rest, st1, h1),
            tail => st2 => h2 => h2))

def Laws.in_vals_preserves_wf(neg, lhs, vals, st, h):
  match vals:
    case Nil{}: h
    case Con{v, rest}:
      Laws.out_wrap_preserves_wf(
        Compile.compile_vals(Con{v, rest}, st),
        "(" ++ lhs ++ Compile.render_in_op(neg),
        "))",
        Laws.vals_preserves_wf(Con{v, rest}, st, h))

def Laws.expr_preserves_wf(e, st, h):
  match e:
    case Ast.EParam{v}:
      Laws.push_preserves_wf(st, v, h)
    case Ast.ECol{_}: h
    case Ast.EQual{_, _}: h
    case Ast.EExcluded{_}: h
    case Ast.ELitText{_}: h
    case Ast.ELitNat{_}: h
    case Ast.EBin{op, left, right}:
      Laws.out_bind_preserves_wf(
        Compile.compile_expr(left, st),
        ls => st1 => Compile.out_bind(Compile.compile_expr(right, st1), rs => st2 =>
          Compile.Out{"(" ++ ls ++ Compile.render_op(op) ++ rs ++ ")", st2}),
        Laws.expr_preserves_wf(left, st, h),
        ls => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_expr(right, st1),
            rs => st2 => Compile.Out{"(" ++ ls ++ Compile.render_op(op) ++ rs ++ ")", st2},
            Laws.expr_preserves_wf(right, st1, h1),
            rs => st2 => h2 => h2))
    case Ast.EIsNull{inner}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "(", " IS NULL)", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EIsNotNull{inner}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "(", " IS NOT NULL)", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EIn{inner, vals}:
      Laws.out_bind_preserves_wf(
        Compile.compile_expr(inner, st),
        lhs => st1 => Compile.compile_in_vals(False{}, lhs, vals, st1),
        Laws.expr_preserves_wf(inner, st, h),
        lhs => st1 => h1 => Laws.in_vals_preserves_wf(False{}, lhs, vals, st1, h1))
    case Ast.ENotIn{inner, vals}:
      Laws.out_bind_preserves_wf(
        Compile.compile_expr(inner, st),
        lhs => st1 => Compile.compile_in_vals(True{}, lhs, vals, st1),
        Laws.expr_preserves_wf(inner, st, h),
        lhs => st1 => h1 => Laws.in_vals_preserves_wf(True{}, lhs, vals, st1, h1))
    case Ast.ECoalesce{a, b}:
      Laws.out_bind_preserves_wf(
        Compile.compile_expr(a, st),
        sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 =>
          Compile.Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}),
        Laws.expr_preserves_wf(a, st, h),
        sa => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_expr(b, st1),
            sb => st2 => Compile.Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2},
            Laws.expr_preserves_wf(b, st1, h1),
            sb => st2 => h2 => h2))
    case Ast.ENullIf{a, b}:
      Laws.out_bind_preserves_wf(
        Compile.compile_expr(a, st),
        sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 =>
          Compile.Out{"NULLIF(" ++ sa ++ ", " ++ sb ++ ")", st2}),
        Laws.expr_preserves_wf(a, st, h),
        sa => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_expr(b, st1),
            sb => st2 => Compile.Out{"NULLIF(" ++ sa ++ ", " ++ sb ++ ")", st2},
            Laws.expr_preserves_wf(b, st1, h1),
            sb => st2 => h2 => h2))
    case Ast.EMax{a, b}:
      Laws.out_bind_preserves_wf(
        Compile.compile_expr(a, st),
        sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 =>
          Compile.Out{"MAX(" ++ sa ++ ", " ++ sb ++ ")", st2}),
        Laws.expr_preserves_wf(a, st, h),
        sa => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_expr(b, st1),
            sb => st2 => Compile.Out{"MAX(" ++ sa ++ ", " ++ sb ++ ")", st2},
            Laws.expr_preserves_wf(b, st1, h1),
            sb => st2 => h2 => h2))
    case Ast.EMin{a, b}:
      Laws.out_bind_preserves_wf(
        Compile.compile_expr(a, st),
        sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 =>
          Compile.Out{"MIN(" ++ sa ++ ", " ++ sb ++ ")", st2}),
        Laws.expr_preserves_wf(a, st, h),
        sa => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_expr(b, st1),
            sb => st2 => Compile.Out{"MIN(" ++ sa ++ ", " ++ sb ++ ")", st2},
            Laws.expr_preserves_wf(b, st1, h1),
            sb => st2 => h2 => h2))
    case Ast.ESum{inner}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "SUM(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ECount{inner}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "COUNT(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ECountAll{}: h
    case Ast.EJsonExtract{doc, path}:
      Laws.out_wrap_preserves_wf(Compile.compile_expr(doc, st), "json_extract(", ", " ++ Compile.quote_lit(path) ++ ")", Laws.expr_preserves_wf(doc, st, h))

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

def Laws.joins_preserves_wf(js, st, h):
  match js:
    case Nil{}: h
    case Con{j, rest}:
      match j:
        case Ast.Join{kind, table, on}:
          Laws.out_bind_preserves_wf(
            Compile.compile_expr(on, st),
            on_sql => st1 => Compile.out_bind(Compile.compile_joins(rest, st1), tail => st2 =>
              Compile.Out{Compile.render_join_kind(kind) ++ Compile.quote_ident(table) ++ " ON " ++ on_sql ++ tail, st2}),
            Laws.expr_preserves_wf(on, st, h),
            on_sql => st1 => h1 =>
              Laws.out_bind_preserves_wf(
                Compile.compile_joins(rest, st1),
                tail => st2 => Compile.Out{Compile.render_join_kind(kind) ++ Compile.quote_ident(table) ++ " ON " ++ on_sql ++ tail, st2},
                Laws.joins_preserves_wf(rest, st1, h1),
                tail => st2 => h2 => h2))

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
      Laws.out_wrap_preserves_wf(
        Compile.compile_subquery(sub, st),
        "((" ++ Compile.join_idents(cols) ++ ") = (",
        "))",
        Laws.subquery_preserves_wf(sub, st, h))

def Laws.maybe_pred_preserves_wf(pre, mp, st, h):
  match mp:
    case None{}: h
    case Some{p}:
      Laws.out_wrap_preserves_wf(Compile.compile_pred(p, st), pre, "", Laws.pred_preserves_wf(p, st, h))

def Laws.select_preserves_wf(sq, st, h):
  match sq:
    case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
      Laws.out_bind_preserves_wf(
        Compile.compile_select_items(items, st),
        item_sql => st1 =>
          Compile.out_bind(Compile.compile_joins(joins, st1), join_sql => st2 =>
            Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 =>
              Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 =>
                Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 =>
                  Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5})))),
        Laws.select_items_preserves_wf(items, st, h),
        item_sql => st1 => h1 =>
          Laws.out_bind_preserves_wf(
            Compile.compile_joins(joins, st1),
            join_sql => st2 =>
              Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), where_sql => st3 =>
                Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 =>
                  Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 =>
                    Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5}))),
            Laws.joins_preserves_wf(joins, st1, h1),
            join_sql => st2 => h2 =>
              Laws.out_bind_preserves_wf(
                Compile.compile_maybe_pred(" WHERE ", filter, st2),
                where_sql => st3 =>
                  Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 =>
                    Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 =>
                      Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5})),
                Laws.maybe_pred_preserves_wf(" WHERE ", filter, st2, h2),
                where_sql => st3 => h3 =>
                  Laws.out_bind_preserves_wf(
                    Compile.compile_maybe_expr(" LIMIT ", limit, st3),
                    limit_sql => st4 =>
                      Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st4), offset_sql => st5 =>
                        Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5}),
                    Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st3, h3),
                    limit_sql => st4 => h4 =>
                      Laws.out_bind_preserves_wf(
                        Compile.compile_maybe_expr(" OFFSET ", offset, st4),
                        offset_sql => st5 =>
                          Compile.Out{"SELECT " ++ Compile.render_distinct(distinct) ++ item_sql ++ Compile.render_from_clause(from) ++ join_sql ++ where_sql ++ Compile.render_order_clause(order_by) ++ limit_sql ++ offset_sql, st5},
                        Laws.maybe_expr_preserves_wf(" OFFSET ", offset, st4, h4),
                        offset_sql => st5 => h5 => h5)))))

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
    case Ast.InsValues{exprs}:
      Laws.out_wrap_preserves_wf(Compile.compile_exprs(exprs, st), "VALUES (", ")", Laws.exprs_preserves_wf(exprs, st, h))
    case Ast.InsSelect{sub}:
      Laws.select_preserves_wf(sub, st, h)

def Laws.conflict_preserves_wf(c, st, h):
  match c:
    case Ast.NoConflict{}: h
    case Ast.DoNothing{_}: h
    case Ast.DoUpdate{target, sets}:
      Laws.out_wrap_preserves_wf(
        Compile.compile_assigns(sets, st),
        " ON CONFLICT" ++ Compile.render_conflict_target(target) ++ " DO UPDATE SET ",
        "",
        Laws.assigns_preserves_wf(sets, st, h))

def Laws.query_preserves_wf(q, st, h):
  match q:
    case Ast.QSelect{sq}:
      Laws.select_preserves_wf(sq, st, h)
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

def Laws.quote_ident_prefixed(name):
  {==}

def Laws.quote_lit_prefixed(s):
  {==}

def Laws.injection_isolated_in_param():
  {==}

def Laws.ident_doubles_quotes():
  {==}

def Laws.empty_in_is_false():
  {==}
