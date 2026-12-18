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
def Laws.is_not_and_substr_sql(): {==}
def Laws.lit_num_sanitized_sql(): {==}
def Laws.do_update_set_where_sql(): {==}
def Laws.json_object_and_group_array_sql(): {==}
def Laws.trigger_when_exists_sql(): {==}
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
    case Con{v, rest}: Laws.append_params_preserves_wf(rest, Compile.st_push_val(st, v), Laws.push_val_preserves_wf(st, v, h))

def Laws.out_wrap_preserves_wf(o, pre, post, h):
  match o:
    case Compile.Out{s, st}: h

def Laws.out_bind_preserves_wf(o, f, ho, hf):
  match o:
    case Compile.Out{s, st}: hf(s, st, ho)

def Laws.vals_preserves_wf(vals, st, h):
  match vals:
    case Nil{}: h
    case Con{v, rest}: Laws.out_bind_preserves_wf(Compile.st_push(st, v), s => st1 => Compile.out_bind(Compile.compile_vals(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(s, ", ", tail), st2}), Laws.push_preserves_wf(st, v, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_vals(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(s, ", ", tail), st2}, Laws.vals_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.in_vals_preserves_wf(neg, lhs, vals, st, h):
  match vals:
    case Nil{}: h
    case Con{v, rest}: Laws.out_wrap_preserves_wf(Compile.compile_vals(Con{v, rest}, st), "(" ++ lhs ++ Ast.render_in_op(neg), "))", Laws.vals_preserves_wf(Con{v, rest}, st, h))

def Laws.expr_preserves_wf(e, st, h):
  match e:
    case Ast.EParam{v}: Laws.push_preserves_wf(st, v, h)
    case Ast.EParamAt{_}: h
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
    case Ast.ELitNum{_}: h
    case Ast.EBin{op, left, right}: Laws.out_bind_preserves_wf(Compile.compile_expr(left, st), ls => st1 => Compile.out_bind(Compile.compile_expr(right, st1), rs => st2 => Compile.Out{"(" ++ ls ++ Ast.render_op(op) ++ rs ++ ")", st2}), Laws.expr_preserves_wf(left, st, h), ls => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(right, st1), rs => st2 => Compile.Out{"(" ++ ls ++ Ast.render_op(op) ++ rs ++ ")", st2}, Laws.expr_preserves_wf(right, st1, h1), rs => st2 => h2 => h2))
    case Ast.ENot{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "(NOT ", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EBetween{inner, low, high}: Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), se => st1 => Compile.out_bind(Compile.compile_expr(low, st1), slo => st2 => Compile.out_bind(Compile.compile_expr(high, st2), shi => st3 => Compile.Out{"(" ++ se ++ " BETWEEN " ++ slo ++ " AND " ++ shi ++ ")", st3})), Laws.expr_preserves_wf(inner, st, h), se => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(low, st1), slo => st2 => Compile.out_bind(Compile.compile_expr(high, st2), shi => st3 => Compile.Out{"(" ++ se ++ " BETWEEN " ++ slo ++ " AND " ++ shi ++ ")", st3}), Laws.expr_preserves_wf(low, st1, h1), slo => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_expr(high, st2), shi => st3 => Compile.Out{"(" ++ se ++ " BETWEEN " ++ slo ++ " AND " ++ shi ++ ")", st3}, Laws.expr_preserves_wf(high, st2, h2), shi => st3 => h3 => h3)))
    case Ast.EIsNull{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "(", " IS NULL)", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EIsNotNull{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "(", " IS NOT NULL)", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EIn{inner, vals}: Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), lhs => st1 => Compile.compile_in_vals(False{}, lhs, vals, st1), Laws.expr_preserves_wf(inner, st, h), lhs => st1 => h1 => Laws.in_vals_preserves_wf(False{}, lhs, vals, st1, h1))
    case Ast.ENotIn{inner, vals}: Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), lhs => st1 => Compile.compile_in_vals(True{}, lhs, vals, st1), Laws.expr_preserves_wf(inner, st, h), lhs => st1 => h1 => Laws.in_vals_preserves_wf(True{}, lhs, vals, st1, h1))
    case Ast.EInLit{inner, lits}: Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), lhs => st1 => Compile.Out{Ast.render_in_lits(False{}, lhs, lits), st1}, Laws.expr_preserves_wf(inner, st, h), lhs => st1 => h1 => h1)
    case Ast.ENotInLit{inner, lits}: Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), lhs => st1 => Compile.Out{Ast.render_in_lits(True{}, lhs, lits), st1}, Laws.expr_preserves_wf(inner, st, h), lhs => st1 => h1 => h1)
    case Ast.ECoalesce{a, b}: Laws.out_bind_preserves_wf(Compile.compile_expr(a, st), sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}), Laws.expr_preserves_wf(a, st, h), sa => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}, Laws.expr_preserves_wf(b, st1, h1), sb => st2 => h2 => h2))
    case Ast.ENullIf{a, b}: Laws.out_bind_preserves_wf(Compile.compile_expr(a, st), sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"NULLIF(" ++ sa ++ ", " ++ sb ++ ")", st2}), Laws.expr_preserves_wf(a, st, h), sa => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"NULLIF(" ++ sa ++ ", " ++ sb ++ ")", st2}, Laws.expr_preserves_wf(b, st1, h1), sb => st2 => h2 => h2))
    case Ast.EMax{a, b}: Laws.out_bind_preserves_wf(Compile.compile_expr(a, st), sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"MAX(" ++ sa ++ ", " ++ sb ++ ")", st2}), Laws.expr_preserves_wf(a, st, h), sa => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"MAX(" ++ sa ++ ", " ++ sb ++ ")", st2}, Laws.expr_preserves_wf(b, st1, h1), sb => st2 => h2 => h2))
    case Ast.EMin{a, b}: Laws.out_bind_preserves_wf(Compile.compile_expr(a, st), sa => st1 => Compile.out_bind(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"MIN(" ++ sa ++ ", " ++ sb ++ ")", st2}), Laws.expr_preserves_wf(a, st, h), sa => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(b, st1), sb => st2 => Compile.Out{"MIN(" ++ sa ++ ", " ++ sb ++ ")", st2}, Laws.expr_preserves_wf(b, st1, h1), sb => st2 => h2 => h2))
    case Ast.EMaxAgg{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "MAX(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EMinAgg{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "MIN(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ESum{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "SUM(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EAvg{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "AVG(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ECount{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "COUNT(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ECountDistinct{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "COUNT(DISTINCT ", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ECountAll{}: h
    case Ast.ELength{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "length(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ELower{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "lower(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EUpper{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "upper(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.ESubstr{inner, start}: Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), se => st1 => Compile.out_bind(Compile.compile_expr(start, st1), ss => st2 => Compile.Out{"substr(" ++ se ++ ", " ++ ss ++ ")", st2}), Laws.expr_preserves_wf(inner, st, h), se => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(start, st1), ss => st2 => Compile.Out{"substr(" ++ se ++ ", " ++ ss ++ ")", st2}, Laws.expr_preserves_wf(start, st1, h1), ss => st2 => h2 => h2))
    case Ast.ESubstrLen{inner, start, len}: Laws.out_bind_preserves_wf(Compile.compile_expr(inner, st), se => st1 => Compile.out_bind(Compile.compile_expr(start, st1), ss => st2 => Compile.out_bind(Compile.compile_expr(len, st2), sl => st3 => Compile.Out{"substr(" ++ se ++ ", " ++ ss ++ ", " ++ sl ++ ")", st3})), Laws.expr_preserves_wf(inner, st, h), se => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(start, st1), ss => st2 => Compile.out_bind(Compile.compile_expr(len, st2), sl => st3 => Compile.Out{"substr(" ++ se ++ ", " ++ ss ++ ", " ++ sl ++ ")", st3}), Laws.expr_preserves_wf(start, st1, h1), ss => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_expr(len, st2), sl => st3 => Compile.Out{"substr(" ++ se ++ ", " ++ ss ++ ", " ++ sl ++ ")", st3}, Laws.expr_preserves_wf(len, st2, h2), sl => st3 => h3 => h3)))
    case Ast.ECase{cond, then_e, else_e}: Laws.out_bind_preserves_wf(Compile.compile_expr(cond, st), sc => st1 => Compile.out_bind(Compile.compile_expr(then_e, st1), st_sql => st2 => Compile.out_bind(Compile.compile_expr(else_e, st2), se => st3 => Compile.Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " ELSE " ++ se ++ " END)", st3})), Laws.expr_preserves_wf(cond, st, h), sc => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(then_e, st1), st_sql => st2 => Compile.out_bind(Compile.compile_expr(else_e, st2), se => st3 => Compile.Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " ELSE " ++ se ++ " END)", st3}), Laws.expr_preserves_wf(then_e, st1, h1), st_sql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_expr(else_e, st2), se => st3 => Compile.Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " ELSE " ++ se ++ " END)", st3}, Laws.expr_preserves_wf(else_e, st2, h2), se => st3 => h3 => h3)))
    case Ast.ECaseOpt{cond, then_e}: Laws.out_bind_preserves_wf(Compile.compile_expr(cond, st), sc => st1 => Compile.out_bind(Compile.compile_expr(then_e, st1), st_sql => st2 => Compile.Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " END)", st2}), Laws.expr_preserves_wf(cond, st, h), sc => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(then_e, st1), st_sql => st2 => Compile.Out{"(CASE WHEN " ++ sc ++ " THEN " ++ st_sql ++ " END)", st2}, Laws.expr_preserves_wf(then_e, st1, h1), st_sql => st2 => h2 => h2))
    case Ast.ECast{inner, ct}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "CAST(", " AS " ++ Ast.render_cast_type(ct) ++ ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EJsonValid{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "json_valid(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EJsonExtract{doc, path}: Laws.out_wrap_preserves_wf(Compile.compile_expr(doc, st), "json_extract(", ", " ++ Ast.quote_lit(path) ++ ")", Laws.expr_preserves_wf(doc, st, h))
    case Ast.EJsonType{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "json_type(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EJsonTypePath{doc, path}: Laws.out_wrap_preserves_wf(Compile.compile_expr(doc, st), "json_type(", ", " ++ Ast.quote_lit(path) ++ ")", Laws.expr_preserves_wf(doc, st, h))
    case Ast.EJsonArrayLength{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "json_array_length(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EJsonGroupArray{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "json_group_array(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EJsonObj{inner}: Laws.out_wrap_preserves_wf(Compile.compile_expr(inner, st), "json_object(", ")", Laws.expr_preserves_wf(inner, st, h))
    case Ast.EJsonPair1{k, v}: Laws.out_wrap_preserves_wf(Compile.compile_expr(v, st), Ast.quote_lit(k) ++ ", ", "", Laws.expr_preserves_wf(v, st, h))
    case Ast.EJsonPairCons{k, v, rest}: Laws.out_bind_preserves_wf(Compile.compile_expr(v, st), vs => st1 => Compile.out_bind(Compile.compile_expr(rest, st1), rs => st2 => Compile.Out{Ast.quote_lit(k) ++ ", " ++ vs ++ ", " ++ rs, st2}), Laws.expr_preserves_wf(v, st, h), vs => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(rest, st1), rs => st2 => Compile.Out{Ast.quote_lit(k) ++ ", " ++ vs ++ ", " ++ rs, st2}, Laws.expr_preserves_wf(rest, st1, h1), rs => st2 => h2 => h2))
    case Ast.EChanges{}: h
    case Ast.EStar{}: h

def Laws.maybe_expr_preserves_wf(pre, m, st, h):
  match m:
    case None{}: h
    case Some{e}: Laws.out_wrap_preserves_wf(Compile.compile_expr(e, st), pre, "", Laws.expr_preserves_wf(e, st, h))

def Laws.exprs_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{e, rest}: Laws.out_bind_preserves_wf(Compile.compile_expr(e, st), s => st1 => Compile.out_bind(Compile.compile_exprs(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(s, ", ", tail), st2}), Laws.expr_preserves_wf(e, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_exprs(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(s, ", ", tail), st2}, Laws.exprs_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.expr_rows_preserves_wf(rows, st, h):
  match rows:
    case Nil{}: h
    case Con{row, rest}: Laws.out_bind_preserves_wf(Compile.compile_exprs(row, st), s => st1 => Compile.out_bind(Compile.compile_expr_rows(rest, st1), tail => st2 => Compile.Out{Ast.join_pair("(" ++ s ++ ")", ", ", tail), st2}), Laws.exprs_preserves_wf(row, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr_rows(rest, st1), tail => st2 => Compile.Out{Ast.join_pair("(" ++ s ++ ")", ", ", tail), st2}, Laws.expr_rows_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.order_one_preserves_wf(o, st, h):
  match o:
    case Ast.OrderBy{_, _}: h
    case Ast.OrderByExpr{e, dir}: Laws.out_wrap_preserves_wf(Compile.compile_expr(e, st), "", Ast.render_dir(dir), Laws.expr_preserves_wf(e, st, h))

def Laws.order_list_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{o, rest}: Laws.out_bind_preserves_wf(Compile.compile_order_one(o, st), s => st1 => Compile.out_bind(Compile.compile_order_list(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(s, ", ", tail), st2}), Laws.order_one_preserves_wf(o, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_order_list(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(s, ", ", tail), st2}, Laws.order_list_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.order_clause_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{o, rest}: Laws.out_wrap_preserves_wf(Compile.compile_order_list(Con{o, rest}, st), " ORDER BY ", "", Laws.order_list_preserves_wf(Con{o, rest}, st, h))

def Laws.from_source_preserves_wf(mf, st, h):
  match mf:
    case None{}: h
    case Some{fs}:
      match fs:
        case Ast.FromTable{_, _}: h
        case Ast.FromJsonEach{arg, alias}: Laws.out_bind_preserves_wf(Compile.compile_expr(arg, st), s => st1 => Compile.Out{" FROM " ++ Ast.render_alias("json_each(" ++ s ++ ")", alias), st1}, Laws.expr_preserves_wf(arg, st, h), s => st1 => h1 => h1)

def Laws.joins_preserves_wf(js, st, h):
  match js:
    case Nil{}: h
    case Con{j, rest}:
      match j:
        case Ast.Join{kind, table, on}: Laws.out_bind_preserves_wf(Compile.compile_expr(on, st), on_sql => st1 => Compile.out_bind(Compile.compile_joins(rest, st1), tail => st2 => Compile.Out{Ast.render_join_kind(kind) ++ Ast.quote_ident(table) ++ " ON " ++ on_sql ++ tail, st2}), Laws.expr_preserves_wf(on, st, h), on_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_joins(rest, st1), tail => st2 => Compile.Out{Ast.render_join_kind(kind) ++ Ast.quote_ident(table) ++ " ON " ++ on_sql ++ tail, st2}, Laws.joins_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))
        case Ast.JoinAlias{kind, table, alias, on}: Laws.out_bind_preserves_wf(Compile.compile_expr(on, st), on_sql => st1 => Compile.out_bind(Compile.compile_joins(rest, st1), tail => st2 => Compile.Out{Ast.render_join_kind(kind) ++ Ast.quote_ident(table) ++ " AS " ++ Ast.quote_ident(alias) ++ " ON " ++ on_sql ++ tail, st2}), Laws.expr_preserves_wf(on, st, h), on_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_joins(rest, st1), tail => st2 => Compile.Out{Ast.render_join_kind(kind) ++ Ast.quote_ident(table) ++ " AS " ++ Ast.quote_ident(alias) ++ " ON " ++ on_sql ++ tail, st2}, Laws.joins_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))
        case Ast.JoinUsing{kind, table, alias, cols}: Laws.out_bind_preserves_wf(Compile.compile_joins(rest, st), tail => st1 => Compile.Out{Ast.render_join_kind(kind) ++ Ast.render_alias(Ast.quote_ident(table), alias) ++ " USING (" ++ Ast.join_idents(cols) ++ ")" ++ tail, st1}, Laws.joins_preserves_wf(rest, st, h), tail => st1 => h1 => h1)

def Laws.select_items_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{item, rest}:
      match item:
        case Ast.SelItem{expr, alias}: Laws.out_bind_preserves_wf(Compile.compile_expr(expr, st), s => st1 => Compile.out_bind(Compile.compile_select_items(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.render_alias(s, alias), ", ", tail), st2}), Laws.expr_preserves_wf(expr, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_select_items(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.render_alias(s, alias), ", ", tail), st2}, Laws.select_items_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.returning_items_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{i, rest}: Laws.out_wrap_preserves_wf(Compile.compile_select_items(Con{i, rest}, st), " RETURNING ", "", Laws.select_items_preserves_wf(Con{i, rest}, st, h))

def Laws.subquery_preserves_wf(sq, st, h):
  match sq:
    case Ast.SubQuery{from, items, filter, order_by, limit}:
      Laws.out_bind_preserves_wf(Compile.compile_select_items(items, st), item_sql => st1 => Compile.out_bind(Compile.compile_maybe_expr(" WHERE ", filter, st1), where_sql => st2 => Compile.out_bind(Compile.compile_order_clause(order_by, st2), ord_sql => st3 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 => Compile.Out{"SELECT " ++ item_sql ++ Ast.render_from_clause(from) ++ where_sql ++ ord_sql ++ limit_sql, st4}))), Laws.select_items_preserves_wf(items, st, h), item_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" WHERE ", filter, st1), where_sql => st2 => Compile.out_bind(Compile.compile_order_clause(order_by, st2), ord_sql => st3 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 => Compile.Out{"SELECT " ++ item_sql ++ Ast.render_from_clause(from) ++ where_sql ++ ord_sql ++ limit_sql, st4})), Laws.maybe_expr_preserves_wf(" WHERE ", filter, st1, h1), where_sql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_order_clause(order_by, st2), ord_sql => st3 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 => Compile.Out{"SELECT " ++ item_sql ++ Ast.render_from_clause(from) ++ where_sql ++ ord_sql ++ limit_sql, st4}), Laws.order_clause_preserves_wf(order_by, st2, h2), ord_sql => st3 => h3 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" LIMIT ", limit, st3), limit_sql => st4 => Compile.Out{"SELECT " ++ item_sql ++ Ast.render_from_clause(from) ++ where_sql ++ ord_sql ++ limit_sql, st4}, Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st3, h3), limit_sql => st4 => h4 => h4))))

def Laws.subquery1_preserves_wf(sq, st, h):
  match sq:
    case Ast.SubQuery1{distinct, from, joins, items, filter, group_by, having, order_by, limit}:
      Laws.out_bind_preserves_wf(Compile.compile_select_items(items, st), isql => st1 => Compile.out_bind(Compile.compile_from_source(from, st1), fsql => st2 => Compile.out_bind(Compile.compile_joins(joins, st2), jsql => st3 => Compile.out_bind(Compile.compile_maybe_expr(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7})))))), Laws.select_items_preserves_wf(items, st, h), isql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_from_source(from, st1), fsql => st2 => Compile.out_bind(Compile.compile_joins(joins, st2), jsql => st3 => Compile.out_bind(Compile.compile_maybe_expr(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7}))))), Laws.from_source_preserves_wf(from, st1, h1), fsql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_joins(joins, st2), jsql => st3 => Compile.out_bind(Compile.compile_maybe_expr(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7})))), Laws.joins_preserves_wf(joins, st2, h2), jsql => st3 => h3 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7}))), Laws.maybe_expr_preserves_wf(" WHERE ", filter, st3, h3), wsql => st4 => h4 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7})), Laws.maybe_expr_preserves_wf(" HAVING ", having, st4, h4), hsql => st5 => h5 => Laws.out_bind_preserves_wf(Compile.compile_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7}), Laws.order_clause_preserves_wf(order_by, st5, h5), osql => st6 => h6 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7}, Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st6, h6), lsql => st7 => h7 => h7)))))))

def Laws.subctes_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{c, rest}:
      match c:
        case Ast.SubCte{name, q}: Laws.out_bind_preserves_wf(Compile.compile_subquery1(q, st), s => st1 => Compile.out_bind(Compile.compile_subctes(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.quote_ident(name) ++ " AS (" ++ s ++ ")", ", ", tail), st2}), Laws.subquery1_preserves_wf(q, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subctes(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.quote_ident(name) ++ " AS (" ++ s ++ ")", ", ", tail), st2}, Laws.subctes_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.subcte_clause_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{c, rest}: Laws.out_wrap_preserves_wf(Compile.compile_subctes(Con{c, rest}, st), "WITH ", " ", Laws.subctes_preserves_wf(Con{c, rest}, st, h))

def Laws.subpred_preserves_wf(p, st, h):
  match p:
    case Ast.SpExpr{e}: Laws.expr_preserves_wf(e, st, h)
    case Ast.SpAnd{l, r}: Laws.out_bind_preserves_wf(Compile.compile_subpred(l, st), ls => st1 => Compile.out_bind(Compile.compile_subpred(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ " AND " ++ rs ++ ")", st2}), Laws.subpred_preserves_wf(l, st, h), ls => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subpred(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ " AND " ++ rs ++ ")", st2}, Laws.subpred_preserves_wf(r, st1, h1), rs => st2 => h2 => h2))
    case Ast.SpOr{l, r}: Laws.out_bind_preserves_wf(Compile.compile_subpred(l, st), ls => st1 => Compile.out_bind(Compile.compile_subpred(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ " OR " ++ rs ++ ")", st2}), Laws.subpred_preserves_wf(l, st, h), ls => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subpred(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ " OR " ++ rs ++ ")", st2}, Laws.subpred_preserves_wf(r, st1, h1), rs => st2 => h2 => h2))
    case Ast.SpNot{inner}: Laws.out_wrap_preserves_wf(Compile.compile_subpred(inner, st), "(NOT ", ")", Laws.subpred_preserves_wf(inner, st, h))
    case Ast.SpExists{sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery1(sub, st), "EXISTS (", ")", Laws.subquery1_preserves_wf(sub, st, h))
    case Ast.SpNotExists{sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery1(sub, st), "NOT EXISTS (", ")", Laws.subquery1_preserves_wf(sub, st, h))
    case Ast.SpInSub{e, sub}: Laws.out_bind_preserves_wf(Compile.compile_expr(e, st), lhs => st1 => Compile.out_bind(Compile.compile_subquery1(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " IN (" ++ ss ++ "))", st2}), Laws.expr_preserves_wf(e, st, h), lhs => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subquery1(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " IN (" ++ ss ++ "))", st2}, Laws.subquery1_preserves_wf(sub, st1, h1), ss => st2 => h2 => h2))
    case Ast.SpNotInSub{e, sub}: Laws.out_bind_preserves_wf(Compile.compile_expr(e, st), lhs => st1 => Compile.out_bind(Compile.compile_subquery1(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " NOT IN (" ++ ss ++ "))", st2}), Laws.expr_preserves_wf(e, st, h), lhs => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subquery1(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " NOT IN (" ++ ss ++ "))", st2}, Laws.subquery1_preserves_wf(sub, st1, h1), ss => st2 => h2 => h2))
    case Ast.SpSubCmp{op, sub, rhs}: Laws.out_bind_preserves_wf(Compile.compile_subquery1(sub, st), ss => st1 => Compile.out_bind(Compile.compile_expr(rhs, st1), rs => st2 => Compile.Out{"((" ++ ss ++ ")" ++ Ast.render_op(op) ++ rs ++ ")", st2}), Laws.subquery1_preserves_wf(sub, st, h), ss => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(rhs, st1), rs => st2 => Compile.Out{"((" ++ ss ++ ")" ++ Ast.render_op(op) ++ rs ++ ")", st2}, Laws.expr_preserves_wf(rhs, st1, h1), rs => st2 => h2 => h2))

def Laws.maybe_subpred_preserves_wf(pre, mp, st, h):
  match mp:
    case None{}: h
    case Some{p}: Laws.out_wrap_preserves_wf(Compile.compile_subpred(p, st), pre, "", Laws.subpred_preserves_wf(p, st, h))

def Laws.subquery2_preserves_wf(sq, st, h):
  match sq:
    case Ast.SubQuery2{distinct, ctes, from, joins, items, filter, group_by, having, order_by, limit}:
      Laws.out_bind_preserves_wf(Compile.compile_subcte_clause(ctes, st), csql => st1 => Compile.out_bind(Compile.compile_select_items(items, st1), isql => st2 => Compile.out_bind(Compile.compile_from_source(from, st2), fsql => st3 => Compile.out_bind(Compile.compile_joins(joins, st3), jsql => st4 => Compile.out_bind(Compile.compile_maybe_subpred(" WHERE ", filter, st4), wsql => st5 => Compile.out_bind(Compile.compile_maybe_subpred(" HAVING ", having, st5), hsql => st6 => Compile.out_bind(Compile.compile_order_clause(order_by, st6), osql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st7), lsql => st8 => Compile.Out{csql ++ "SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st8}))))))), Laws.subcte_clause_preserves_wf(ctes, st, h), csql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_select_items(items, st1), isql => st2 => Compile.out_bind(Compile.compile_from_source(from, st2), fsql => st3 => Compile.out_bind(Compile.compile_joins(joins, st3), jsql => st4 => Compile.out_bind(Compile.compile_maybe_subpred(" WHERE ", filter, st4), wsql => st5 => Compile.out_bind(Compile.compile_maybe_subpred(" HAVING ", having, st5), hsql => st6 => Compile.out_bind(Compile.compile_order_clause(order_by, st6), osql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st7), lsql => st8 => Compile.Out{csql ++ "SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st8})))))), Laws.select_items_preserves_wf(items, st1, h1), isql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_from_source(from, st2), fsql => st3 => Compile.out_bind(Compile.compile_joins(joins, st3), jsql => st4 => Compile.out_bind(Compile.compile_maybe_subpred(" WHERE ", filter, st4), wsql => st5 => Compile.out_bind(Compile.compile_maybe_subpred(" HAVING ", having, st5), hsql => st6 => Compile.out_bind(Compile.compile_order_clause(order_by, st6), osql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st7), lsql => st8 => Compile.Out{csql ++ "SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st8}))))), Laws.from_source_preserves_wf(from, st2, h2), fsql => st3 => h3 => Laws.out_bind_preserves_wf(Compile.compile_joins(joins, st3), jsql => st4 => Compile.out_bind(Compile.compile_maybe_subpred(" WHERE ", filter, st4), wsql => st5 => Compile.out_bind(Compile.compile_maybe_subpred(" HAVING ", having, st5), hsql => st6 => Compile.out_bind(Compile.compile_order_clause(order_by, st6), osql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st7), lsql => st8 => Compile.Out{csql ++ "SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st8})))), Laws.joins_preserves_wf(joins, st3, h3), jsql => st4 => h4 => Laws.out_bind_preserves_wf(Compile.compile_maybe_subpred(" WHERE ", filter, st4), wsql => st5 => Compile.out_bind(Compile.compile_maybe_subpred(" HAVING ", having, st5), hsql => st6 => Compile.out_bind(Compile.compile_order_clause(order_by, st6), osql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st7), lsql => st8 => Compile.Out{csql ++ "SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st8}))), Laws.maybe_subpred_preserves_wf(" WHERE ", filter, st4, h4), wsql => st5 => h5 => Laws.out_bind_preserves_wf(Compile.compile_maybe_subpred(" HAVING ", having, st5), hsql => st6 => Compile.out_bind(Compile.compile_order_clause(order_by, st6), osql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st7), lsql => st8 => Compile.Out{csql ++ "SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st8})), Laws.maybe_subpred_preserves_wf(" HAVING ", having, st5, h5), hsql => st6 => h6 => Laws.out_bind_preserves_wf(Compile.compile_order_clause(order_by, st6), osql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st7), lsql => st8 => Compile.Out{csql ++ "SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st8}), Laws.order_clause_preserves_wf(order_by, st6, h6), osql => st7 => h7 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" LIMIT ", limit, st7), lsql => st8 => Compile.Out{csql ++ "SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st8}, Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st7, h7), lsql => st8 => h8 => h8))))))))

def Laws.subexpr_preserves_wf(e, st, h):
  match e:
    case Ast.SeExpr{inner}: Laws.expr_preserves_wf(inner, st, h)
    case Ast.SeSub{sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery2(sub, st), "(", ")", Laws.subquery2_preserves_wf(sub, st, h))
    case Ast.SeCoalesce{a, b}: Laws.out_bind_preserves_wf(Compile.compile_subexpr(a, st), sa => st1 => Compile.out_bind(Compile.compile_subexpr(b, st1), sb => st2 => Compile.Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}), Laws.subexpr_preserves_wf(a, st, h), sa => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subexpr(b, st1), sb => st2 => Compile.Out{"COALESCE(" ++ sa ++ ", " ++ sb ++ ")", st2}, Laws.subexpr_preserves_wf(b, st1, h1), sb => st2 => h2 => h2))
    case Ast.SeBin{op, l, r}: Laws.out_bind_preserves_wf(Compile.compile_subexpr(l, st), ls => st1 => Compile.out_bind(Compile.compile_subexpr(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ Ast.render_op(op) ++ rs ++ ")", st2}), Laws.subexpr_preserves_wf(l, st, h), ls => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subexpr(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ Ast.render_op(op) ++ rs ++ ")", st2}, Laws.subexpr_preserves_wf(r, st1, h1), rs => st2 => h2 => h2))
    case Ast.SeExists{sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery2(sub, st), "EXISTS (", ")", Laws.subquery2_preserves_wf(sub, st, h))
    case Ast.SeNotExists{sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery2(sub, st), "NOT EXISTS (", ")", Laws.subquery2_preserves_wf(sub, st, h))
    case Ast.SeJsonGroupArray{inner}: Laws.out_wrap_preserves_wf(Compile.compile_subexpr(inner, st), "json_group_array(", ")", Laws.subexpr_preserves_wf(inner, st, h))
    case Ast.SeJsonObj{inner}: Laws.out_wrap_preserves_wf(Compile.compile_subexpr(inner, st), "json_object(", ")", Laws.subexpr_preserves_wf(inner, st, h))
    case Ast.SeJsonPair1{k, v}: Laws.out_wrap_preserves_wf(Compile.compile_subexpr(v, st), Ast.quote_lit(k) ++ ", ", "", Laws.subexpr_preserves_wf(v, st, h))
    case Ast.SeJsonPairCons{k, v, rest}: Laws.out_bind_preserves_wf(Compile.compile_subexpr(v, st), vs => st1 => Compile.out_bind(Compile.compile_subexpr(rest, st1), rs => st2 => Compile.Out{Ast.quote_lit(k) ++ ", " ++ vs ++ ", " ++ rs, st2}), Laws.subexpr_preserves_wf(v, st, h), vs => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subexpr(rest, st1), rs => st2 => Compile.Out{Ast.quote_lit(k) ++ ", " ++ vs ++ ", " ++ rs, st2}, Laws.subexpr_preserves_wf(rest, st1, h1), rs => st2 => h2 => h2))

def Laws.rich_items_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{item, rest}:
      match item:
        case Ast.RichSel{expr, alias}: Laws.out_bind_preserves_wf(Compile.compile_subexpr(expr, st), s => st1 => Compile.out_bind(Compile.compile_rich_items(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.render_alias(s, alias), ", ", tail), st2}), Laws.subexpr_preserves_wf(expr, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_rich_items(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.render_alias(s, alias), ", ", tail), st2}, Laws.rich_items_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.rich_order_one_preserves_wf(o, st, h):
  match o:
    case Ast.ROrdCol{_, _}: h
    case Ast.ROrdExpr{e, dir}: Laws.out_wrap_preserves_wf(Compile.compile_expr(e, st), "", Ast.render_dir(dir), Laws.expr_preserves_wf(e, st, h))
    case Ast.ROrdExists{sub, dir}: Laws.out_wrap_preserves_wf(Compile.compile_subquery1(sub, st), "EXISTS (", ")" ++ Ast.render_dir(dir), Laws.subquery1_preserves_wf(sub, st, h))

def Laws.rich_order_list_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{o, rest}: Laws.out_bind_preserves_wf(Compile.compile_rich_order_one(o, st), s => st1 => Compile.out_bind(Compile.compile_rich_order_list(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(s, ", ", tail), st2}), Laws.rich_order_one_preserves_wf(o, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_rich_order_list(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(s, ", ", tail), st2}, Laws.rich_order_list_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.rich_order_clause_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{o, rest}: Laws.out_wrap_preserves_wf(Compile.compile_rich_order_list(Con{o, rest}, st), " ORDER BY ", "", Laws.rich_order_list_preserves_wf(Con{o, rest}, st, h))

def Laws.pred_preserves_wf(p, st, h):
  match p:
    case Ast.PExpr{e}: Laws.expr_preserves_wf(e, st, h)
    case Ast.PSubExpr{e}: Laws.subexpr_preserves_wf(e, st, h)
    case Ast.PAnd{l, r}: Laws.out_bind_preserves_wf(Compile.compile_pred(l, st), ls => st1 => Compile.out_bind(Compile.compile_pred(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ " AND " ++ rs ++ ")", st2}), Laws.pred_preserves_wf(l, st, h), ls => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_pred(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ " AND " ++ rs ++ ")", st2}, Laws.pred_preserves_wf(r, st1, h1), rs => st2 => h2 => h2))
    case Ast.POr{l, r}: Laws.out_bind_preserves_wf(Compile.compile_pred(l, st), ls => st1 => Compile.out_bind(Compile.compile_pred(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ " OR " ++ rs ++ ")", st2}), Laws.pred_preserves_wf(l, st, h), ls => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_pred(r, st1), rs => st2 => Compile.Out{"(" ++ ls ++ " OR " ++ rs ++ ")", st2}, Laws.pred_preserves_wf(r, st1, h1), rs => st2 => h2 => h2))
    case Ast.PNot{inner}: Laws.out_wrap_preserves_wf(Compile.compile_pred(inner, st), "(NOT ", ")", Laws.pred_preserves_wf(inner, st, h))
    case Ast.PSubCmp{op, sub, rhs}: Laws.out_bind_preserves_wf(Compile.compile_subquery(sub, st), ss => st1 => Compile.out_bind(Compile.compile_expr(rhs, st1), rs => st2 => Compile.Out{"((" ++ ss ++ ")" ++ Ast.render_op(op) ++ rs ++ ")", st2}), Laws.subquery_preserves_wf(sub, st, h), ss => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_expr(rhs, st1), rs => st2 => Compile.Out{"((" ++ ss ++ ")" ++ Ast.render_op(op) ++ rs ++ ")", st2}, Laws.expr_preserves_wf(rhs, st1, h1), rs => st2 => h2 => h2))
    case Ast.PTupleEq{cols, sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery(sub, st), "((" ++ Ast.join_idents(cols) ++ ") = (", "))", Laws.subquery_preserves_wf(sub, st, h))
    case Ast.PExists{sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery(sub, st), "EXISTS (", ")", Laws.subquery_preserves_wf(sub, st, h))
    case Ast.PNotExists{sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery(sub, st), "NOT EXISTS (", ")", Laws.subquery_preserves_wf(sub, st, h))
    case Ast.PExists2{sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery2(sub, st), "EXISTS (", ")", Laws.subquery2_preserves_wf(sub, st, h))
    case Ast.PNotExists2{sub}: Laws.out_wrap_preserves_wf(Compile.compile_subquery2(sub, st), "NOT EXISTS (", ")", Laws.subquery2_preserves_wf(sub, st, h))
    case Ast.PInSub{e, sub}: Laws.out_bind_preserves_wf(Compile.compile_expr(e, st), lhs => st1 => Compile.out_bind(Compile.compile_subquery(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " IN (" ++ ss ++ "))", st2}), Laws.expr_preserves_wf(e, st, h), lhs => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subquery(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " IN (" ++ ss ++ "))", st2}, Laws.subquery_preserves_wf(sub, st1, h1), ss => st2 => h2 => h2))
    case Ast.PInSub2{e, sub}: Laws.out_bind_preserves_wf(Compile.compile_expr(e, st), lhs => st1 => Compile.out_bind(Compile.compile_subquery2(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " IN (" ++ ss ++ "))", st2}), Laws.expr_preserves_wf(e, st, h), lhs => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subquery2(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " IN (" ++ ss ++ "))", st2}, Laws.subquery2_preserves_wf(sub, st1, h1), ss => st2 => h2 => h2))
    case Ast.PNotInSub2{e, sub}: Laws.out_bind_preserves_wf(Compile.compile_expr(e, st), lhs => st1 => Compile.out_bind(Compile.compile_subquery2(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " NOT IN (" ++ ss ++ "))", st2}), Laws.expr_preserves_wf(e, st, h), lhs => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_subquery2(sub, st1), ss => st2 => Compile.Out{"(" ++ lhs ++ " NOT IN (" ++ ss ++ "))", st2}, Laws.subquery2_preserves_wf(sub, st1, h1), ss => st2 => h2 => h2))

def Laws.maybe_pred_preserves_wf(pre, mp, st, h):
  match mp:
    case None{}: h
    case Some{p}: Laws.out_wrap_preserves_wf(Compile.compile_pred(p, st), pre, "", Laws.pred_preserves_wf(p, st, h))

def Laws.select_preserves_wf(sq, st, h):
  match sq:
    case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
      Laws.out_bind_preserves_wf(Compile.compile_select_items(items, st), isql => st1 => Compile.out_bind(Compile.compile_joins(joins, st1), jsql => st2 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), wsql => st3 => Compile.out_bind(Compile.compile_order_clause(order_by, st3), osql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st4), lsql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), fsql => st6 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_clause(from) ++ jsql ++ wsql ++ osql ++ lsql ++ fsql, st6}))))), Laws.select_items_preserves_wf(items, st, h), isql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_joins(joins, st1), jsql => st2 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), wsql => st3 => Compile.out_bind(Compile.compile_order_clause(order_by, st3), osql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st4), lsql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), fsql => st6 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_clause(from) ++ jsql ++ wsql ++ osql ++ lsql ++ fsql, st6})))), Laws.joins_preserves_wf(joins, st1, h1), jsql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHERE ", filter, st2), wsql => st3 => Compile.out_bind(Compile.compile_order_clause(order_by, st3), osql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st4), lsql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), fsql => st6 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_clause(from) ++ jsql ++ wsql ++ osql ++ lsql ++ fsql, st6}))), Laws.maybe_pred_preserves_wf(" WHERE ", filter, st2, h2), wsql => st3 => h3 => Laws.out_bind_preserves_wf(Compile.compile_order_clause(order_by, st3), osql => st4 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st4), lsql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), fsql => st6 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_clause(from) ++ jsql ++ wsql ++ osql ++ lsql ++ fsql, st6})), Laws.order_clause_preserves_wf(order_by, st3, h3), osql => st4 => h4 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" LIMIT ", limit, st4), lsql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st5), fsql => st6 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_clause(from) ++ jsql ++ wsql ++ osql ++ lsql ++ fsql, st6}), Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st4, h4), lsql => st5 => h5 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" OFFSET ", offset, st5), fsql => st6 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_clause(from) ++ jsql ++ wsql ++ osql ++ lsql ++ fsql, st6}, Laws.maybe_expr_preserves_wf(" OFFSET ", offset, st5, h5), fsql => st6 => h6 => h6))))))

def Laws.select_ex_preserves_wf(sq, fa, gb, hv, st, h):
  match sq:
    case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
      Laws.out_bind_preserves_wf(Compile.compile_select_items(items, st), isql => st1 => Compile.out_bind(Compile.compile_joins(joins, st1), jsql => st2 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), wsql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", hv, st3), hsql => st4 => Compile.out_bind(Compile.compile_order_clause(order_by, st4), osql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st5), lsql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st6), fsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_alias(from, fa) ++ jsql ++ wsql ++ Ast.render_group_clause(gb) ++ hsql ++ osql ++ lsql ++ fsql, st7})))))), Laws.select_items_preserves_wf(items, st, h), isql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_joins(joins, st1), jsql => st2 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st2), wsql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", hv, st3), hsql => st4 => Compile.out_bind(Compile.compile_order_clause(order_by, st4), osql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st5), lsql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st6), fsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_alias(from, fa) ++ jsql ++ wsql ++ Ast.render_group_clause(gb) ++ hsql ++ osql ++ lsql ++ fsql, st7}))))), Laws.joins_preserves_wf(joins, st1, h1), jsql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHERE ", filter, st2), wsql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", hv, st3), hsql => st4 => Compile.out_bind(Compile.compile_order_clause(order_by, st4), osql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st5), lsql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st6), fsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_alias(from, fa) ++ jsql ++ wsql ++ Ast.render_group_clause(gb) ++ hsql ++ osql ++ lsql ++ fsql, st7})))), Laws.maybe_pred_preserves_wf(" WHERE ", filter, st2, h2), wsql => st3 => h3 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" HAVING ", hv, st3), hsql => st4 => Compile.out_bind(Compile.compile_order_clause(order_by, st4), osql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st5), lsql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st6), fsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_alias(from, fa) ++ jsql ++ wsql ++ Ast.render_group_clause(gb) ++ hsql ++ osql ++ lsql ++ fsql, st7}))), Laws.maybe_pred_preserves_wf(" HAVING ", hv, st3, h3), hsql => st4 => h4 => Laws.out_bind_preserves_wf(Compile.compile_order_clause(order_by, st4), osql => st5 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st5), lsql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st6), fsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_alias(from, fa) ++ jsql ++ wsql ++ Ast.render_group_clause(gb) ++ hsql ++ osql ++ lsql ++ fsql, st7})), Laws.order_clause_preserves_wf(order_by, st4, h4), osql => st5 => h5 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" LIMIT ", limit, st5), lsql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st6), fsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_alias(from, fa) ++ jsql ++ wsql ++ Ast.render_group_clause(gb) ++ hsql ++ osql ++ lsql ++ fsql, st7}), Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st5, h5), lsql => st6 => h6 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" OFFSET ", offset, st6), fsql => st7 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ Ast.render_from_alias(from, fa) ++ jsql ++ wsql ++ Ast.render_group_clause(gb) ++ hsql ++ osql ++ lsql ++ fsql, st7}, Laws.maybe_expr_preserves_wf(" OFFSET ", offset, st6, h6), fsql => st7 => h7 => h7)))))))

def Laws.assigns_preserves_wf(xs, st, h):
  match xs:
    case Nil{}: h
    case Con{a, rest}:
      match a:
        case Ast.Assign{col, expr}: Laws.out_bind_preserves_wf(Compile.compile_expr(expr, st), s => st1 => Compile.out_bind(Compile.compile_assigns(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.quote_ident(col) ++ " = " ++ s, ", ", tail), st2}), Laws.expr_preserves_wf(expr, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_assigns(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.quote_ident(col) ++ " = " ++ s, ", ", tail), st2}, Laws.assigns_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))
        case Ast.AssignSub{col, sub}: Laws.out_bind_preserves_wf(Compile.compile_subquery1(sub, st), s => st1 => Compile.out_bind(Compile.compile_assigns(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.quote_ident(col) ++ " = (" ++ s ++ ")", ", ", tail), st2}), Laws.subquery1_preserves_wf(sub, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_assigns(rest, st1), tail => st2 => Compile.Out{Ast.join_pair(Ast.quote_ident(col) ++ " = (" ++ s ++ ")", ", ", tail), st2}, Laws.assigns_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.insert_source_preserves_wf(src, st, h):
  match src:
    case Ast.InsValues{exprs}: Laws.out_wrap_preserves_wf(Compile.compile_exprs(exprs, st), "VALUES (", ")", Laws.exprs_preserves_wf(exprs, st, h))
    case Ast.InsMultiValues{rows}: Laws.out_wrap_preserves_wf(Compile.compile_expr_rows(rows, st), "VALUES ", "", Laws.expr_rows_preserves_wf(rows, st, h))
    case Ast.InsSelect{sub}: Laws.select_preserves_wf(sub, st, h)

def Laws.conflict_preserves_wf(c, st, h):
  match c:
    case Ast.NoConflict{}: h
    case Ast.DoNothing{_}: h
    case Ast.DoUpdate{target, sets}: Laws.out_wrap_preserves_wf(Compile.compile_assigns(sets, st), " ON CONFLICT" ++ Ast.render_conflict_target(target) ++ " DO UPDATE SET ", "", Laws.assigns_preserves_wf(sets, st, h))
    case Ast.DoUpdateWhere{target, target_where, sets}: Laws.out_bind_preserves_wf(Compile.compile_expr(target_where, st), w_sql => st1 => Compile.out_bind(Compile.compile_assigns(sets, st1), s_sql => st2 => Compile.Out{" ON CONFLICT" ++ Ast.render_conflict_target(target) ++ " WHERE " ++ w_sql ++ " DO UPDATE SET " ++ s_sql, st2}), Laws.expr_preserves_wf(target_where, st, h), w_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_assigns(sets, st1), s_sql => st2 => Compile.Out{" ON CONFLICT" ++ Ast.render_conflict_target(target) ++ " WHERE " ++ w_sql ++ " DO UPDATE SET " ++ s_sql, st2}, Laws.assigns_preserves_wf(sets, st1, h1), s_sql => st2 => h2 => h2))
    case Ast.DoUpdateSetWhere{target, sets, set_where}: Laws.out_bind_preserves_wf(Compile.compile_assigns(sets, st), s_sql => st1 => Compile.out_bind(Compile.compile_pred(set_where, st1), w_sql => st2 => Compile.Out{" ON CONFLICT" ++ Ast.render_conflict_target(target) ++ " DO UPDATE SET " ++ s_sql ++ " WHERE " ++ w_sql, st2}), Laws.assigns_preserves_wf(sets, st, h), s_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_pred(set_where, st1), w_sql => st2 => Compile.Out{" ON CONFLICT" ++ Ast.render_conflict_target(target) ++ " DO UPDATE SET " ++ s_sql ++ " WHERE " ++ w_sql, st2}, Laws.pred_preserves_wf(set_where, st1, h1), w_sql => st2 => h2 => h2))

def Laws.query_preserves_wf(q, st, h):
  match q:
    case Ast.QSelect{sq}: Laws.select_preserves_wf(sq, st, h)
    case Ast.QSelectEx{sq, fa, gb, hv}: Laws.select_ex_preserves_wf(sq, fa, gb, hv, st, h)
    case Ast.QSelectRich{distinct, from, joins, items, filter, group_by, having, order_by, limit, offset}:
      Laws.out_bind_preserves_wf(Compile.compile_rich_items(items, st), isql => st1 => Compile.out_bind(Compile.compile_from_source(from, st1), fsql => st2 => Compile.out_bind(Compile.compile_joins(joins, st2), jsql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st7), offsql => st8 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ offsql, st8}))))))), Laws.rich_items_preserves_wf(items, st, h), isql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_from_source(from, st1), fsql => st2 => Compile.out_bind(Compile.compile_joins(joins, st2), jsql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st7), offsql => st8 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ offsql, st8})))))), Laws.from_source_preserves_wf(from, st1, h1), fsql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_joins(joins, st2), jsql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st7), offsql => st8 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ offsql, st8}))))), Laws.joins_preserves_wf(joins, st2, h2), jsql => st3 => h3 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st7), offsql => st8 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ offsql, st8})))), Laws.maybe_pred_preserves_wf(" WHERE ", filter, st3, h3), wsql => st4 => h4 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st7), offsql => st8 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ offsql, st8}))), Laws.maybe_pred_preserves_wf(" HAVING ", having, st4, h4), hsql => st5 => h5 => Laws.out_bind_preserves_wf(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st7), offsql => st8 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ offsql, st8})), Laws.rich_order_clause_preserves_wf(order_by, st5, h5), osql => st6 => h6 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.out_bind(Compile.compile_maybe_expr(" OFFSET ", offset, st7), offsql => st8 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ offsql, st8}), Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st6, h6), lsql => st7 => h7 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" OFFSET ", offset, st7), offsql => st8 => Compile.Out{"SELECT " ++ Ast.render_distinct(distinct) ++ isql ++ fsql ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql ++ offsql, st8}, Laws.maybe_expr_preserves_wf(" OFFSET ", offset, st7, h7), offsql => st8 => h8 => h8))))))))
    case Ast.QSelectFrom{inner, alias, joins, items, filter, group_by, having, order_by, limit}:
      Laws.out_bind_preserves_wf(Compile.compile_rich_items(items, st), isql => st1 => Compile.out_bind(Compile.compile_query_st(inner, st1), insql => st2 => Compile.out_bind(Compile.compile_joins(joins, st2), jsql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ isql ++ " FROM " ++ Ast.render_alias("(" ++ insql ++ ")", alias) ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7})))))), Laws.rich_items_preserves_wf(items, st, h), isql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_query_st(inner, st1), insql => st2 => Compile.out_bind(Compile.compile_joins(joins, st2), jsql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ isql ++ " FROM " ++ Ast.render_alias("(" ++ insql ++ ")", alias) ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7}))))), Laws.query_preserves_wf(inner, st1, h1), insql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_joins(joins, st2), jsql => st3 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ isql ++ " FROM " ++ Ast.render_alias("(" ++ insql ++ ")", alias) ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7})))), Laws.joins_preserves_wf(joins, st2, h2), jsql => st3 => h3 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHERE ", filter, st3), wsql => st4 => Compile.out_bind(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ isql ++ " FROM " ++ Ast.render_alias("(" ++ insql ++ ")", alias) ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7}))), Laws.maybe_pred_preserves_wf(" WHERE ", filter, st3, h3), wsql => st4 => h4 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" HAVING ", having, st4), hsql => st5 => Compile.out_bind(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ isql ++ " FROM " ++ Ast.render_alias("(" ++ insql ++ ")", alias) ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7})), Laws.maybe_pred_preserves_wf(" HAVING ", having, st4, h4), hsql => st5 => h5 => Laws.out_bind_preserves_wf(Compile.compile_rich_order_clause(order_by, st5), osql => st6 => Compile.out_bind(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ isql ++ " FROM " ++ Ast.render_alias("(" ++ insql ++ ")", alias) ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7}), Laws.rich_order_clause_preserves_wf(order_by, st5, h5), osql => st6 => h6 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" LIMIT ", limit, st6), lsql => st7 => Compile.Out{"SELECT " ++ isql ++ " FROM " ++ Ast.render_alias("(" ++ insql ++ ")", alias) ++ jsql ++ wsql ++ Ast.render_group_clause(group_by) ++ hsql ++ osql ++ lsql, st7}, Laws.maybe_expr_preserves_wf(" LIMIT ", limit, st6, h6), lsql => st7 => h7 => h7)))))))
    case Ast.QSelectExists{inner, alias}: Laws.out_bind_preserves_wf(Compile.compile_query_st(inner, st), s => st1 => Compile.Out{"SELECT " ++ Ast.render_alias("EXISTS (" ++ s ++ ")", alias), st1}, Laws.query_preserves_wf(inner, st, h), s => st1 => h1 => h1)
    case Ast.QUnion{all, left, right}: Laws.out_bind_preserves_wf(Compile.compile_query_st(left, st), ls => st1 => Compile.out_bind(Compile.compile_query_st(right, st1), rs => st2 => Compile.Out{ls ++ Ast.render_union_kw(all) ++ rs, st2}), Laws.query_preserves_wf(left, st, h), ls => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_query_st(right, st1), rs => st2 => Compile.Out{ls ++ Ast.render_union_kw(all) ++ rs, st2}, Laws.query_preserves_wf(right, st1, h1), rs => st2 => h2 => h2))
    case Ast.QInsert{table, cols, source, conflict, returning}:
      head : String = "INSERT INTO " ++ Ast.quote_ident(table) ++ " (" ++ Ast.join_idents(cols) ++ ") "
      Laws.out_bind_preserves_wf(Compile.compile_insert_source(source, st), src_sql => st1 => Compile.out_bind(Compile.compile_conflict(conflict, st1), conf_sql => st2 => Compile.Out{head ++ src_sql ++ conf_sql ++ Ast.render_returning(returning), st2}), Laws.insert_source_preserves_wf(source, st, h), src_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_conflict(conflict, st1), conf_sql => st2 => Compile.Out{head ++ src_sql ++ conf_sql ++ Ast.render_returning(returning), st2}, Laws.conflict_preserves_wf(conflict, st1, h1), conf_sql => st2 => h2 => h2))
    case Ast.QInsertQuery{table, cols, source, conflict, returning}:
      head : String = "INSERT INTO " ++ Ast.quote_ident(table) ++ " (" ++ Ast.join_idents(cols) ++ ") "
      Laws.out_bind_preserves_wf(Compile.compile_query_st(source, st), src_sql => st1 => Compile.out_bind(Compile.compile_conflict(conflict, st1), conf_sql => st2 => Compile.out_bind(Compile.compile_returning_items(returning, st2), ret_sql => st3 => Compile.Out{head ++ src_sql ++ conf_sql ++ ret_sql, st3})), Laws.query_preserves_wf(source, st, h), src_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_conflict(conflict, st1), conf_sql => st2 => Compile.out_bind(Compile.compile_returning_items(returning, st2), ret_sql => st3 => Compile.Out{head ++ src_sql ++ conf_sql ++ ret_sql, st3}), Laws.conflict_preserves_wf(conflict, st1, h1), conf_sql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_returning_items(returning, st2), ret_sql => st3 => Compile.Out{head ++ src_sql ++ conf_sql ++ ret_sql, st3}, Laws.returning_items_preserves_wf(returning, st2, h2), ret_sql => st3 => h3 => h3)))
    case Ast.QInsertValsRet{table, cols, exprs, conflict, returning}:
      head : String = "INSERT INTO " ++ Ast.quote_ident(table) ++ " (" ++ Ast.join_idents(cols) ++ ") VALUES ("
      Laws.out_bind_preserves_wf(Compile.compile_exprs(exprs, st), v_sql => st1 => Compile.out_bind(Compile.compile_conflict(conflict, st1), conf_sql => st2 => Compile.out_bind(Compile.compile_returning_items(returning, st2), ret_sql => st3 => Compile.Out{head ++ v_sql ++ ")" ++ conf_sql ++ ret_sql, st3})), Laws.exprs_preserves_wf(exprs, st, h), v_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_conflict(conflict, st1), conf_sql => st2 => Compile.out_bind(Compile.compile_returning_items(returning, st2), ret_sql => st3 => Compile.Out{head ++ v_sql ++ ")" ++ conf_sql ++ ret_sql, st3}), Laws.conflict_preserves_wf(conflict, st1, h1), conf_sql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_returning_items(returning, st2), ret_sql => st3 => Compile.Out{head ++ v_sql ++ ")" ++ conf_sql ++ ret_sql, st3}, Laws.returning_items_preserves_wf(returning, st2, h2), ret_sql => st3 => h3 => h3)))
    case Ast.QUpdate{table, sets, filter, returning}: Laws.out_bind_preserves_wf(Compile.compile_assigns(sets, st), set_sql => st1 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st1), where_sql => st2 => Compile.Out{"UPDATE " ++ Ast.quote_ident(table) ++ " SET " ++ set_sql ++ where_sql ++ Ast.render_returning(returning), st2}), Laws.assigns_preserves_wf(sets, st, h), set_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHERE ", filter, st1), where_sql => st2 => Compile.Out{"UPDATE " ++ Ast.quote_ident(table) ++ " SET " ++ set_sql ++ where_sql ++ Ast.render_returning(returning), st2}, Laws.maybe_pred_preserves_wf(" WHERE ", filter, st1, h1), where_sql => st2 => h2 => h2))
    case Ast.QUpdateEx{table, alias, sets, filter, returning}: Laws.out_bind_preserves_wf(Compile.compile_assigns(sets, st), set_sql => st1 => Compile.out_bind(Compile.compile_maybe_pred(" WHERE ", filter, st1), where_sql => st2 => Compile.out_bind(Compile.compile_returning_items(returning, st2), ret_sql => st3 => Compile.Out{"UPDATE " ++ Ast.render_alias(Ast.quote_ident(table), alias) ++ " SET " ++ set_sql ++ where_sql ++ ret_sql, st3})), Laws.assigns_preserves_wf(sets, st, h), set_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHERE ", filter, st1), where_sql => st2 => Compile.out_bind(Compile.compile_returning_items(returning, st2), ret_sql => st3 => Compile.Out{"UPDATE " ++ Ast.render_alias(Ast.quote_ident(table), alias) ++ " SET " ++ set_sql ++ where_sql ++ ret_sql, st3}), Laws.maybe_pred_preserves_wf(" WHERE ", filter, st1, h1), where_sql => st2 => h2 => Laws.out_bind_preserves_wf(Compile.compile_returning_items(returning, st2), ret_sql => st3 => Compile.Out{"UPDATE " ++ Ast.render_alias(Ast.quote_ident(table), alias) ++ " SET " ++ set_sql ++ where_sql ++ ret_sql, st3}, Laws.returning_items_preserves_wf(returning, st2, h2), ret_sql => st3 => h3 => h3)))
    case Ast.QDelete{table, filter, returning}: Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHERE ", filter, st), where_sql => st1 => Compile.Out{"DELETE FROM " ++ Ast.quote_ident(table) ++ where_sql ++ Ast.render_returning(returning), st1}, Laws.maybe_pred_preserves_wf(" WHERE ", filter, st, h), where_sql => st1 => h1 => h1)
    case Ast.QWith{name, cte, body}: Laws.out_bind_preserves_wf(Compile.compile_select(cte, st), cte_sql => st1 => Compile.out_bind(Compile.compile_query_st(body, st1), body_sql => st2 => Compile.Out{"WITH " ++ Ast.quote_ident(name) ++ " AS (" ++ cte_sql ++ ") " ++ body_sql, st2}), Laws.select_preserves_wf(cte, st, h), cte_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_query_st(body, st1), body_sql => st2 => Compile.Out{"WITH " ++ Ast.quote_ident(name) ++ " AS (" ++ cte_sql ++ ") " ++ body_sql, st2}, Laws.query_preserves_wf(body, st1, h1), body_sql => st2 => h2 => h2))
    case Ast.QWithQuery{name, cte, +body}: Laws.out_bind_preserves_wf(Compile.compile_query_st(cte, st), csql => st1 => Compile.out_bind(Compile.compile_query_st(body, st1), bsql => st2 => Compile.Out{"WITH " ++ Ast.quote_ident(name) ++ " AS (" ++ csql ++ ")" ++ Compile.with_body_sep(Compile.is_with_next(body)) ++ bsql, st2}), Laws.query_preserves_wf(cte, st, h), csql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_query_st(body, st1), bsql => st2 => Compile.Out{"WITH " ++ Ast.quote_ident(name) ++ " AS (" ++ csql ++ ")" ++ Compile.with_body_sep(Compile.is_with_next(body)) ++ bsql, st2}, Laws.query_preserves_wf(body, st1, h1), bsql => st2 => h2 => h2))
    case Ast.QWithNext{name, cte, +body}: Laws.out_bind_preserves_wf(Compile.compile_query_st(cte, st), csql => st1 => Compile.out_bind(Compile.compile_query_st(body, st1), bsql => st2 => Compile.Out{", " ++ Ast.quote_ident(name) ++ " AS (" ++ csql ++ ")" ++ Compile.with_body_sep(Compile.is_with_next(body)) ++ bsql, st2}), Laws.query_preserves_wf(cte, st, h), csql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_query_st(body, st1), bsql => st2 => Compile.Out{", " ++ Ast.quote_ident(name) ++ " AS (" ++ csql ++ ")" ++ Compile.with_body_sep(Compile.is_with_next(body)) ++ bsql, st2}, Laws.query_preserves_wf(body, st1, h1), bsql => st2 => h2 => h2))
    case Ast.QRaw{_, params}: Laws.append_params_preserves_wf(params, st, h)

def Laws.compile_all_length(qs):
  match qs:
    case Nil{}: {==}
    case Con{_, rest}: Equal.cong(Nat, Nat, n => Succ{n}, List.length(&2, Ast.SqlStmt, Compile.compile_all(rest)), List.length(&2, Ast.Query, rest), Laws.compile_all_length(rest))

def Laws.col_constraint_preserves_wf(c, st, h):
  match c:
    case Ddl.CNotNull{}: h
    case Ddl.CPrimaryKey{}: h
    case Ddl.CPrimaryKeyAutoincrement{}: h
    case Ddl.CUnique{}: h
    case Ddl.CDefault{_}: h
    case Ddl.CReferences{_, _, _, _}: h
    case Ddl.CCheck{expr}: Laws.out_wrap_preserves_wf(Compile.compile_expr(expr, st), "CHECK (", ")", Laws.expr_preserves_wf(expr, st, h))

def Laws.col_constraints_preserves_wf(cs, st, h):
  match cs:
    case Nil{}: h
    case Con{c, rest}: Laws.out_bind_preserves_wf(Ddl.compile_col_constraint(c, st), s => st1 => Compile.out_bind(Ddl.compile_col_constraints(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, " ", tail), st2}), Laws.col_constraint_preserves_wf(c, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_col_constraints(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, " ", tail), st2}, Laws.col_constraints_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.col_def_preserves_wf(cd, st, h):
  match cd:
    case Ddl.ColDef{name, col_type, constraints}:
      head : String = Compile.quote_ident(name) ++ " " ++ Ddl.render_col_type(col_type)
      Laws.out_bind_preserves_wf(Ddl.compile_col_constraints(constraints, st), csql => st1 => Compile.Out{Compile.join_pair(head, " ", csql), st1}, Laws.col_constraints_preserves_wf(constraints, st, h), csql => st1 => h1 => h1)

def Laws.col_defs_preserves_wf(cds, st, h):
  match cds:
    case Nil{}: h
    case Con{cd, rest}: Laws.out_bind_preserves_wf(Ddl.compile_col_def(cd, st), s => st1 => Compile.out_bind(Ddl.compile_col_defs(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}), Laws.col_def_preserves_wf(cd, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_col_defs(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}, Laws.col_defs_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.table_constraint_preserves_wf(tc, st, h):
  match tc:
    case Ddl.TcPrimaryKey{_}: h
    case Ddl.TcUnique{_}: h
    case Ddl.TcForeignKey{_, _, _, _, _}: h
    case Ddl.TcCheck{expr}: Laws.out_wrap_preserves_wf(Compile.compile_expr(expr, st), "CHECK (", ")", Laws.expr_preserves_wf(expr, st, h))

def Laws.table_constraints_preserves_wf(tcs, st, h):
  match tcs:
    case Nil{}: h
    case Con{tc, rest}: Laws.out_bind_preserves_wf(Ddl.compile_table_constraint(tc, st), s => st1 => Compile.out_bind(Ddl.compile_table_constraints(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}), Laws.table_constraint_preserves_wf(tc, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_table_constraints(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}, Laws.table_constraints_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.index_key_preserves_wf(k, st, h):
  match k:
    case Ddl.IxCol{_, _}: h
    case Ddl.IxExpr{expr, dir}: Laws.out_wrap_preserves_wf(Compile.compile_expr(expr, st), "", Ddl.render_opt_dir(dir), Laws.expr_preserves_wf(expr, st, h))

def Laws.index_keys_preserves_wf(ks, st, h):
  match ks:
    case Nil{}: h
    case Con{k, rest}: Laws.out_bind_preserves_wf(Ddl.compile_index_key(k, st), s => st1 => Compile.out_bind(Ddl.compile_index_keys(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}), Laws.index_key_preserves_wf(k, st, h), s => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_index_keys(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s, ", ", tail), st2}, Laws.index_keys_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.trigger_stmt_preserves_wf(ts, st, h):
  match ts:
    case Ddl.TrigQuery{q}: Laws.query_preserves_wf(q, st, h)
    case Ddl.TrigRaise{_}: h

def Laws.trigger_body_preserves_wf(stmts, st, h):
  match stmts:
    case Nil{}: h
    case Con{s, rest}: Laws.out_bind_preserves_wf(Ddl.compile_trigger_stmt(s, st), s_sql => st1 => Compile.out_bind(Ddl.compile_trigger_body(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s_sql ++ ";", " ", tail), st2}), Laws.trigger_stmt_preserves_wf(s, st, h), s_sql => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_trigger_body(rest, st1), tail => st2 => Compile.Out{Compile.join_pair(s_sql ++ ";", " ", tail), st2}, Laws.trigger_body_preserves_wf(rest, st1, h1), tail => st2 => h2 => h2))

def Laws.ddl_preserves_wf(d, st, h):
  match d:
    case Ddl.CreateTable{if_not_exists, name, cols, constraints, strict}:
      Laws.out_bind_preserves_wf(Ddl.compile_col_defs(cols, st), col_sql => st1 => Compile.out_bind(Ddl.compile_table_constraints(constraints, st1), tc_sql => st2 => Compile.Out{"CREATE TABLE " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " (" ++ Compile.join_pair(col_sql, ", ", tc_sql) ++ ")" ++ Ddl.render_strict(strict), st2}), Laws.col_defs_preserves_wf(cols, st, h), col_sql => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_table_constraints(constraints, st1), tc_sql => st2 => Compile.Out{"CREATE TABLE " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " (" ++ Compile.join_pair(col_sql, ", ", tc_sql) ++ ")" ++ Ddl.render_strict(strict), st2}, Laws.table_constraints_preserves_wf(constraints, st1, h1), tc_sql => st2 => h2 => h2))
    case Ddl.CreateIndex{unique, if_not_exists, name, table, keys, where_pred}:
      Laws.out_bind_preserves_wf(Ddl.compile_index_keys(keys, st), keys_sql => st1 => Compile.out_bind(Compile.compile_maybe_expr(" WHERE ", where_pred, st1), where_sql => st2 => Compile.Out{"CREATE " ++ Ddl.render_unique_kw(unique) ++ "INDEX " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " ON " ++ Compile.quote_ident(table) ++ " (" ++ keys_sql ++ ")" ++ where_sql, st2}), Laws.index_keys_preserves_wf(keys, st, h), keys_sql => st1 => h1 => Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" WHERE ", where_pred, st1), where_sql => st2 => Compile.Out{"CREATE " ++ Ddl.render_unique_kw(unique) ++ "INDEX " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " ON " ++ Compile.quote_ident(table) ++ " (" ++ keys_sql ++ ")" ++ where_sql, st2}, Laws.maybe_expr_preserves_wf(" WHERE ", where_pred, st1, h1), where_sql => st2 => h2 => h2))
    case Ddl.CreateTrigger{if_not_exists, name, timing, event, table, when_pred, body}:
      Laws.out_bind_preserves_wf(Compile.compile_maybe_expr(" WHEN ", when_pred, st), when_sql => st1 => Compile.out_bind(Ddl.compile_trigger_body(body, st1), body_sql => st2 => Compile.Out{"CREATE TRIGGER " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " " ++ Ddl.render_trigger_timing(timing) ++ " " ++ Ddl.render_trigger_event(event) ++ " ON " ++ Compile.quote_ident(table) ++ " FOR EACH ROW" ++ when_sql ++ " BEGIN " ++ body_sql ++ " END", st2}), Laws.maybe_expr_preserves_wf(" WHEN ", when_pred, st, h), when_sql => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_trigger_body(body, st1), body_sql => st2 => Compile.Out{"CREATE TRIGGER " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " " ++ Ddl.render_trigger_timing(timing) ++ " " ++ Ddl.render_trigger_event(event) ++ " ON " ++ Compile.quote_ident(table) ++ " FOR EACH ROW" ++ when_sql ++ " BEGIN " ++ body_sql ++ " END", st2}, Laws.trigger_body_preserves_wf(body, st1, h1), body_sql => st2 => h2 => h2))
    case Ddl.CreateTriggerPred{if_not_exists, name, timing, event, table, when_pred, body}:
      Laws.out_bind_preserves_wf(Compile.compile_maybe_pred(" WHEN ", when_pred, st), when_sql => st1 => Compile.out_bind(Ddl.compile_trigger_body(body, st1), body_sql => st2 => Compile.Out{"CREATE TRIGGER " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " " ++ Ddl.render_trigger_timing(timing) ++ " " ++ Ddl.render_trigger_event(event) ++ " ON " ++ Compile.quote_ident(table) ++ " FOR EACH ROW" ++ when_sql ++ " BEGIN " ++ body_sql ++ " END", st2}), Laws.maybe_pred_preserves_wf(" WHEN ", when_pred, st, h), when_sql => st1 => h1 => Laws.out_bind_preserves_wf(Ddl.compile_trigger_body(body, st1), body_sql => st2 => Compile.Out{"CREATE TRIGGER " ++ Ddl.render_if_not_exists(if_not_exists) ++ Compile.quote_ident(name) ++ " " ++ Ddl.render_trigger_timing(timing) ++ " " ++ Ddl.render_trigger_event(event) ++ " ON " ++ Compile.quote_ident(table) ++ " FOR EACH ROW" ++ when_sql ++ " BEGIN " ++ body_sql ++ " END", st2}, Laws.trigger_body_preserves_wf(body, st1, h1), body_sql => st2 => h2 => h2))
    case Ddl.AlterAddColumn{table, col}: Laws.out_bind_preserves_wf(Ddl.compile_col_def(col, st), col_sql => st1 => Compile.Out{"ALTER TABLE " ++ Compile.quote_ident(table) ++ " ADD COLUMN " ++ col_sql, st1}, Laws.col_def_preserves_wf(col, st, h), col_sql => st1 => h1 => h1)
    case Ddl.AlterRenameTable{_, _}: h
    case Ddl.AlterRenameColumn{_, _, _}: h
    case Ddl.DropTable{_, _}: h
    case Ddl.DropIndex{_, _}: h
    case Ddl.DropTrigger{_, _}: h

def Laws.ledger_init_preserves_wf(cfg, st, h): Laws.ddl_preserves_wf(Mig.ledger_init_ddl_for(cfg), st, h)
def Laws.list_applied_preserves_wf(cfg, st, h): Laws.query_preserves_wf(Mig.list_applied_query_for(cfg), st, h)
def Laws.record_migration_preserves_wf(cfg, m, ts, st, h): Laws.query_preserves_wf(Mig.record_migration_query_for(cfg, m, ts), st, h)

def Laws.migration_step_preserves_wf(s, st, h):
  match s:
    case Mig.MStepDdl{d}: Laws.ddl_preserves_wf(d, st, h)
    case Mig.MStepQuery{q}: Laws.query_preserves_wf(q, st, h)

def Laws.compile_steps_length(xs):
  match xs:
    case Nil{}: {==}
    case Con{_, rest}: Equal.cong(Nat, Nat, n => Succ{n}, List.length(&2, Ast.SqlStmt, Mig.compile_steps(rest)), List.length(&2, Mig.MigrationStep, rest), Laws.compile_steps_length(rest))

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
    case Con{s, rest}: Laws.steps_preserve_wf(rest, Compile.out_st(Mig.compile_step_st(s, st)), Laws.migration_step_preserves_wf(s, st, h))

def Laws.schema_migration_preserves_wf(s, ine, ver, name): Laws.steps_preserve_wf(Mig.migration_steps(Spec.schema_to_migration(ver, name, ine, s)), Compile.st_init(), Laws.init_wf())
def Laws.diff_migration_preserves_wf(prev, next, hints, ver, name): Laws.steps_preserve_wf(Mig.migration_steps(Diff.diff_migration(prev, next, hints, ver, name)), Compile.st_init(), Laws.init_wf())
