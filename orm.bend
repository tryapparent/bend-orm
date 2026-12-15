import Base
import ./compiler/ast.bend as Ast
import ./compiler/compile.bend as Compile

# Values
# ------

def null() -> Ast.Val: Ast.VNull{}
def text(value: String) -> Ast.Val: Ast.VText{value}
def nat(value: Nat) -> Ast.Val: Ast.VNat{value}
def int(neg: Bool, mag: Nat) -> Ast.Val: Ast.VInt{neg, mag}
def u32(value: U32) -> Ast.Val: Ast.VU32{value}
def bool(value: Bool) -> Ast.Val: Ast.VBool{value}

def maybe_text(m: Maybe<&2, String>) -> Ast.Val:
  match m:
    case None{}: Ast.VNull{}
    case Some{v}: Ast.VText{v}

def maybe_nat(m: Maybe<&2, Nat>) -> Ast.Val:
  match m:
    case None{}: Ast.VNull{}
    case Some{v}: Ast.VNat{v}

def maybe_u32(m: Maybe<&2, U32>) -> Ast.Val:
  match m:
    case None{}: Ast.VNull{}
    case Some{v}: Ast.VU32{v}

def maybe_bool(m: Maybe<&2, Bool>) -> Ast.Val:
  match m:
    case None{}: Ast.VNull{}
    case Some{v}: Ast.VBool{v}

# Expressions
# -----------

def param(v: Ast.Val) -> Ast.Expr: Ast.EParam{v}
def param_null() -> Ast.Expr: Ast.EParam{Ast.VNull{}}
def param_text(v: String) -> Ast.Expr: Ast.EParam{Ast.VText{v}}
def param_nat(v: Nat) -> Ast.Expr: Ast.EParam{Ast.VNat{v}}
def param_int(neg: Bool, mag: Nat) -> Ast.Expr: Ast.EParam{Ast.VInt{neg, mag}}
def param_u32(v: U32) -> Ast.Expr: Ast.EParam{Ast.VU32{v}}
def param_bool(v: Bool) -> Ast.Expr: Ast.EParam{Ast.VBool{v}}
def param_maybe_text(m: Maybe<&2, String>) -> Ast.Expr: Ast.EParam{maybe_text(m)}
def param_maybe_nat(m: Maybe<&2, Nat>) -> Ast.Expr: Ast.EParam{maybe_nat(m)}
def param_maybe_u32(m: Maybe<&2, U32>) -> Ast.Expr: Ast.EParam{maybe_u32(m)}
def param_maybe_bool(m: Maybe<&2, Bool>) -> Ast.Expr: Ast.EParam{maybe_bool(m)}

def col(name: String) -> Ast.Expr: Ast.ECol{name}
def qual(table: String, column: String) -> Ast.Expr: Ast.EQual{table, column}
def excluded(column: String) -> Ast.Expr: Ast.EExcluded{column}
def lit_null() -> Ast.Expr: Ast.ELitNull{}
def lit_text(value: String) -> Ast.Expr: Ast.ELitText{value}
def lit_nat(value: Nat) -> Ast.Expr: Ast.ELitNat{value}
def lit_int(neg: Bool, mag: Nat) -> Ast.Expr: Ast.ELitInt{neg, mag}

def eq(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpEq{}, a, b}
def ne(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpNe{}, a, b}
def lt(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpLt{}, a, b}
def le(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpLe{}, a, b}
def gt(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpGt{}, a, b}
def ge(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpGe{}, a, b}
def and_e(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpAnd{}, a, b}
def or_e(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpOr{}, a, b}
def add(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpAdd{}, a, b}
def sub(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EBin{Ast.OpSub{}, a, b}
def not_e(e: Ast.Expr) -> Ast.Expr: Ast.ENot{e}
def between(e: Ast.Expr, lo: Ast.Expr, hi: Ast.Expr) -> Ast.Expr: Ast.EBetween{e, lo, hi}
def is_null(e: Ast.Expr) -> Ast.Expr: Ast.EIsNull{e}
def is_not_null(e: Ast.Expr) -> Ast.Expr: Ast.EIsNotNull{e}
def coalesce(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.ECoalesce{a, b}
def nullif(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.ENullIf{a, b}
def max2(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EMax{a, b}
def min2(a: Ast.Expr, b: Ast.Expr) -> Ast.Expr: Ast.EMin{a, b}
def sum(e: Ast.Expr) -> Ast.Expr: Ast.ESum{e}
def count(e: Ast.Expr) -> Ast.Expr: Ast.ECount{e}
def count_all() -> Ast.Expr: Ast.ECountAll{}
def length(e: Ast.Expr) -> Ast.Expr: Ast.ELength{e}
def json_valid(e: Ast.Expr) -> Ast.Expr: Ast.EJsonValid{e}

def texts_to_vals(xs: List<&2, String>) -> List<&2, Ast.Val>:
  match xs:
    case Nil{}: Nil{}
    case Con{s, rest}: Con{Ast.VText{s}, texts_to_vals(rest)}

def nats_to_vals(xs: List<&2, Nat>) -> List<&2, Ast.Val>:
  match xs:
    case Nil{}: Nil{}
    case Con{n, rest}: Con{Ast.VNat{n}, nats_to_vals(rest)}

def in_vals(e: Ast.Expr, vals: List<&2, Ast.Val>) -> Ast.Expr:
  Ast.EIn{e, vals}

def not_in_vals(e: Ast.Expr, vals: List<&2, Ast.Val>) -> Ast.Expr:
  Ast.ENotIn{e, vals}

def in_texts(e: Ast.Expr, xs: List<&2, String>) -> Ast.Expr:
  Ast.EIn{e, texts_to_vals(xs)}

def not_in_texts(e: Ast.Expr, xs: List<&2, String>) -> Ast.Expr:
  Ast.ENotIn{e, texts_to_vals(xs)}

def in_nats(e: Ast.Expr, xs: List<&2, Nat>) -> Ast.Expr:
  Ast.EIn{e, nats_to_vals(xs)}

def not_in_nats(e: Ast.Expr, xs: List<&2, Nat>) -> Ast.Expr:
  Ast.ENotIn{e, nats_to_vals(xs)}

def json_extract(doc: Ast.Expr, path: String) -> Ast.Expr:
  Ast.EJsonExtract{doc, path}

def col_eq_text(column: String, value: String) -> Ast.Expr:
  eq(col(column), param_text(value))

def col_eq_nat(column: String, value: Nat) -> Ast.Expr:
  eq(col(column), param_nat(value))

def col_eq_u32(column: String, value: U32) -> Ast.Expr:
  eq(col(column), param_u32(value))

def col_le_nat(column: String, value: Nat) -> Ast.Expr:
  le(col(column), param_nat(value))

def col_is_null(column: String) -> Ast.Expr:
  is_null(col(column))

def and_exprs_go(xs: List<&2, Ast.Expr>, acc: Ast.Expr) -> Ast.Expr:
  match xs:
    case Nil{}: acc
    case Con{e, rest}: and_exprs_go(rest, and_e(acc, e))

def and_exprs(xs: List<&2, Ast.Expr>) -> Maybe<&2, Ast.Expr>:
  match xs:
    case Nil{}: None{}
    case Con{e, rest}: Some{and_exprs_go(rest, e)}

# Predicates
# ----------

def pred(e: Ast.Expr) -> Ast.Pred:
  Ast.PExpr{e}

def pred_and(a: Ast.Pred, b: Ast.Pred) -> Ast.Pred:
  Ast.PAnd{a, b}

def pred_or(a: Ast.Pred, b: Ast.Pred) -> Ast.Pred:
  Ast.POr{a, b}

def pred_sub_le(sq: Ast.SubQuery, rhs: Ast.Expr) -> Ast.Pred:
  Ast.PSubCmp{Ast.OpLe{}, sq, rhs}

def pred_sub_lt(sq: Ast.SubQuery, rhs: Ast.Expr) -> Ast.Pred:
  Ast.PSubCmp{Ast.OpLt{}, sq, rhs}

def pred_sub_eq(sq: Ast.SubQuery, rhs: Ast.Expr) -> Ast.Pred:
  Ast.PSubCmp{Ast.OpEq{}, sq, rhs}

def pred_tuple_eq(cols: List<&2, String>, sq: Ast.SubQuery) -> Ast.Pred:
  Ast.PTupleEq{cols, sq}

def pred_all_go(xs: List<&2, Ast.Expr>, acc: Ast.Pred) -> Ast.Pred:
  match xs:
    case Nil{}: acc
    case Con{e, rest}: pred_all_go(rest, Ast.PAnd{acc, Ast.PExpr{e}})

def pred_all(xs: List<&2, Ast.Expr>) -> Maybe<&2, Ast.Pred>:
  match xs:
    case Nil{}: None{}
    case Con{e, rest}: Some{pred_all_go(rest, Ast.PExpr{e})}

# Select items & ordering
# -----------------------

def sel(column: String) -> Ast.SelectItem:
  Ast.SelItem{Ast.ECol{column}, None{}}

def sel_as(column: String, alias: String) -> Ast.SelectItem:
  Ast.SelItem{Ast.ECol{column}, Some{alias}}

def sel_expr(expr: Ast.Expr) -> Ast.SelectItem:
  Ast.SelItem{expr, None{}}

def sel_expr_as(expr: Ast.Expr, alias: String) -> Ast.SelectItem:
  Ast.SelItem{expr, Some{alias}}

def sel_cols(cols: List<&2, String>) -> List<&2, Ast.SelectItem>:
  match cols:
    case Nil{}: Nil{}
    case Con{c, rest}: Con{sel(c), sel_cols(rest)}

def asc(column: String) -> Ast.OrderBy:
  Ast.OrderBy{column, Ast.Asc{}}

def desc(column: String) -> Ast.OrderBy:
  Ast.OrderBy{column, Ast.Desc{}}

def asc_all(cols: List<&2, String>) -> List<&2, Ast.OrderBy>:
  match cols:
    case Nil{}: Nil{}
    case Con{c, rest}: Con{asc(c), asc_all(rest)}

# Fields & assignments
# --------------------

def field(column: String, expr: Ast.Expr) -> Ast.Field: Ast.Field{column, expr}
def field_text(column: String, value: String) -> Ast.Field: Ast.Field{column, param_text(value)}
def field_nat(column: String, value: Nat) -> Ast.Field: Ast.Field{column, param_nat(value)}
def field_int(column: String, neg: Bool, mag: Nat) -> Ast.Field: Ast.Field{column, param_int(neg, mag)}
def field_u32(column: String, value: U32) -> Ast.Field: Ast.Field{column, param_u32(value)}
def field_bool(column: String, value: Bool) -> Ast.Field: Ast.Field{column, param_bool(value)}
def field_maybe_text(column: String, value: Maybe<&2, String>) -> Ast.Field: Ast.Field{column, param_maybe_text(value)}
def field_maybe_nat(column: String, value: Maybe<&2, Nat>) -> Ast.Field: Ast.Field{column, param_maybe_nat(value)}
def field_maybe_u32(column: String, value: Maybe<&2, U32>) -> Ast.Field: Ast.Field{column, param_maybe_u32(value)}
def field_maybe_bool(column: String, value: Maybe<&2, Bool>) -> Ast.Field: Ast.Field{column, param_maybe_bool(value)}
def field_lit_text(column: String, value: String) -> Ast.Field: Ast.Field{column, lit_text(value)}
def field_lit_nat(column: String, value: Nat) -> Ast.Field: Ast.Field{column, lit_nat(value)}

def set(column: String, expr: Ast.Expr) -> Ast.Assign: Ast.Assign{column, expr}
def set_null(column: String) -> Ast.Assign: Ast.Assign{column, param_null()}
def set_text(column: String, value: String) -> Ast.Assign: Ast.Assign{column, param_text(value)}
def set_nat(column: String, value: Nat) -> Ast.Assign: Ast.Assign{column, param_nat(value)}
def set_int(column: String, neg: Bool, mag: Nat) -> Ast.Assign: Ast.Assign{column, param_int(neg, mag)}
def set_u32(column: String, value: U32) -> Ast.Assign: Ast.Assign{column, param_u32(value)}
def set_bool(column: String, value: Bool) -> Ast.Assign: Ast.Assign{column, param_bool(value)}
def set_maybe_text(column: String, value: Maybe<&2, String>) -> Ast.Assign: Ast.Assign{column, param_maybe_text(value)}
def set_maybe_nat(column: String, value: Maybe<&2, Nat>) -> Ast.Assign: Ast.Assign{column, param_maybe_nat(value)}
def set_maybe_u32(column: String, value: Maybe<&2, U32>) -> Ast.Assign: Ast.Assign{column, param_maybe_u32(value)}
def set_maybe_bool(column: String, value: Maybe<&2, Bool>) -> Ast.Assign: Ast.Assign{column, param_maybe_bool(value)}

def set_excluded(+column: String) -> Ast.Assign:
  Ast.Assign{column, Ast.EExcluded{column}}

def set_excluded_all(cols: List<&2, String>) -> List<&2, Ast.Assign>:
  match cols:
    case Nil{}: Nil{}
    case Con{c, rest}: Con{set_excluded(c), set_excluded_all(rest)}

def fields_cols(fs: List<&2, Ast.Field>) -> List<&2, String>:
  match fs:
    case Nil{}: Nil{}
    case Con{f, rest}:
      match f:
        case Ast.Field{c, _}: Con{c, fields_cols(rest)}

def fields_exprs(fs: List<&2, Ast.Field>) -> List<&2, Ast.Expr>:
  match fs:
    case Nil{}: Nil{}
    case Con{f, rest}:
      match f:
        case Ast.Field{_, e}: Con{e, fields_exprs(rest)}

# Subquery & Query builders
# -------------------------

def subquery(table: String, items: List<&2, Ast.SelectItem>,
    filter: Maybe<&2, Ast.Expr>, order_by: List<&2, Ast.OrderBy>,
    limit: Maybe<&2, Ast.Expr>) -> Ast.SubQuery:
  Ast.SubQuery{Some{table}, items, filter, order_by, limit}

def select_query(table: String, items: List<&2, Ast.SelectItem>,
    filter: Maybe<&2, Ast.Pred>, order_by: List<&2, Ast.OrderBy>,
    limit: Maybe<&2, Ast.Expr>) -> Ast.SelectQuery:
  Ast.SelectQuery{False{}, Some{table}, Nil{}, items, filter, order_by, limit, None{}}

def select_values_query(items: List<&2, Ast.SelectItem>,
    filter: Maybe<&2, Ast.Pred>) -> Ast.SelectQuery:
  Ast.SelectQuery{False{}, None{}, Nil{}, items, filter, Nil{}, None{}, None{}}

def select(table: String, cols: List<&2, String>) -> Ast.Query:
  Ast.QSelect{Ast.SelectQuery{False{}, Some{table}, Nil{}, sel_cols(cols), None{}, Nil{}, None{}, None{}}}

def select_items(table: String, items: List<&2, Ast.SelectItem>) -> Ast.Query:
  Ast.QSelect{Ast.SelectQuery{False{}, Some{table}, Nil{}, items, None{}, Nil{}, None{}, None{}}}

def insert(table: String, +fs: List<&2, Ast.Field>) -> Ast.Query:
  Ast.QInsert{table, fields_cols(fs), Ast.InsValues{fields_exprs(fs)}, Ast.NoConflict{}, Nil{}}

def insert_from(table: String, cols: List<&2, String>, sq: Ast.SelectQuery) -> Ast.Query:
  Ast.QInsert{table, cols, Ast.InsSelect{sq}, Ast.NoConflict{}, Nil{}}

def update(table: String, sets: List<&2, Ast.Assign>) -> Ast.Query:
  Ast.QUpdate{table, sets, None{}, Nil{}}

def delete(table: String) -> Ast.Query:
  Ast.QDelete{table, None{}, Nil{}}

def raw(sql: String, params: List<&2, Ast.Val>) -> Ast.Query:
  Ast.QRaw{sql, params}

def with_cte(name: String, cte: Ast.SelectQuery, body: Ast.Query) -> Ast.Query:
  Ast.QWith{name, cte, body}

def combine_pred(existing: Maybe<&2, Ast.Pred>, p: Ast.Pred) -> Maybe<&2, Ast.Pred>:
  match existing:
    case None{}: Some{p}
    case Some{prev}: Some{Ast.PAnd{prev, p}}

def with_pred(q: Ast.Query, p: Ast.Pred) -> Ast.Query:
  match q:
    case Ast.QSelect{sq}:
      match sq:
        case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
          Ast.QSelect{Ast.SelectQuery{distinct, from, joins, items, combine_pred(filter, p), order_by, limit, offset}}
    case Ast.QUpdate{table, sets, filter, returning}:
      Ast.QUpdate{table, sets, combine_pred(filter, p), returning}
    case Ast.QDelete{table, filter, returning}:
      Ast.QDelete{table, combine_pred(filter, p), returning}
    case Ast.QInsert{table, cols, source, conflict, returning}:
      Ast.QInsert{table, cols, source, conflict, returning}
    case Ast.QWith{name, cte, body}:
      Ast.QWith{name, cte, with_pred(body, p)}
    case Ast.QRaw{sql, params}:
      Ast.QRaw{sql, params}

def with_where(q: Ast.Query, expr: Ast.Expr) -> Ast.Query:
  with_pred(q, Ast.PExpr{expr})

def with_pred_maybe(q: Ast.Query, mp: Maybe<&2, Ast.Pred>) -> Ast.Query:
  match mp:
    case None{}: q
    case Some{p}: with_pred(q, p)

def with_where_all(q: Ast.Query, exprs: List<&2, Ast.Expr>) -> Ast.Query:
  with_pred_maybe(q, pred_all(exprs))

def with_distinct(q: Ast.Query) -> Ast.Query:
  match q:
    case Ast.QSelect{sq}:
      match sq:
        case Ast.SelectQuery{_, from, joins, items, filter, order_by, limit, offset}:
          Ast.QSelect{Ast.SelectQuery{True{}, from, joins, items, filter, order_by, limit, offset}}
    case Ast.QInsert{table, cols, source, conflict, returning}:
      Ast.QInsert{table, cols, source, conflict, returning}
    case Ast.QUpdate{table, sets, filter, returning}:
      Ast.QUpdate{table, sets, filter, returning}
    case Ast.QDelete{table, filter, returning}:
      Ast.QDelete{table, filter, returning}
    case Ast.QWith{name, cte, body}:
      Ast.QWith{name, cte, with_distinct(body)}
    case Ast.QRaw{sql, params}:
      Ast.QRaw{sql, params}

def append_join(joins: List<&2, Ast.Join>, j: Ast.Join) -> List<&2, Ast.Join>:
  List.append(&2, Ast.Join, joins, [j])

def with_join(q: Ast.Query, kind: Ast.JoinKind, table: String, on: Ast.Expr) -> Ast.Query:
  match q:
    case Ast.QSelect{sq}:
      match sq:
        case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, offset}:
          Ast.QSelect{Ast.SelectQuery{distinct, from, append_join(joins, Ast.Join{kind, table, on}), items, filter, order_by, limit, offset}}
    case Ast.QInsert{t, cols, source, conflict, returning}:
      Ast.QInsert{t, cols, source, conflict, returning}
    case Ast.QUpdate{t, sets, filter, returning}:
      Ast.QUpdate{t, sets, filter, returning}
    case Ast.QDelete{t, filter, returning}:
      Ast.QDelete{t, filter, returning}
    case Ast.QWith{name, cte, body}:
      Ast.QWith{name, cte, with_join(body, kind, table, on)}
    case Ast.QRaw{sql, params}:
      Ast.QRaw{sql, params}

def inner_join(q: Ast.Query, table: String, on: Ast.Expr) -> Ast.Query:
  with_join(q, Ast.JoinInner{}, table, on)

def left_join(q: Ast.Query, table: String, on: Ast.Expr) -> Ast.Query:
  with_join(q, Ast.JoinLeft{}, table, on)

def with_order(q: Ast.Query, orders: List<&2, Ast.OrderBy>) -> Ast.Query:
  match q:
    case Ast.QSelect{sq}:
      match sq:
        case Ast.SelectQuery{distinct, from, joins, items, filter, _, limit, offset}:
          Ast.QSelect{Ast.SelectQuery{distinct, from, joins, items, filter, orders, limit, offset}}
    case Ast.QInsert{table, cols, source, conflict, returning}:
      Ast.QInsert{table, cols, source, conflict, returning}
    case Ast.QUpdate{table, sets, filter, returning}:
      Ast.QUpdate{table, sets, filter, returning}
    case Ast.QDelete{table, filter, returning}:
      Ast.QDelete{table, filter, returning}
    case Ast.QWith{name, cte, body}:
      Ast.QWith{name, cte, with_order(body, orders)}
    case Ast.QRaw{sql, params}:
      Ast.QRaw{sql, params}

def with_limit(q: Ast.Query, lim: Ast.Expr) -> Ast.Query:
  match q:
    case Ast.QSelect{sq}:
      match sq:
        case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, _, offset}:
          Ast.QSelect{Ast.SelectQuery{distinct, from, joins, items, filter, order_by, Some{lim}, offset}}
    case Ast.QInsert{table, cols, source, conflict, returning}:
      Ast.QInsert{table, cols, source, conflict, returning}
    case Ast.QUpdate{table, sets, filter, returning}:
      Ast.QUpdate{table, sets, filter, returning}
    case Ast.QDelete{table, filter, returning}:
      Ast.QDelete{table, filter, returning}
    case Ast.QWith{name, cte, body}:
      Ast.QWith{name, cte, with_limit(body, lim)}
    case Ast.QRaw{sql, params}:
      Ast.QRaw{sql, params}

def with_limit_nat(q: Ast.Query, n: Nat) -> Ast.Query:
  with_limit(q, param_nat(n))

def with_offset(q: Ast.Query, off: Ast.Expr) -> Ast.Query:
  match q:
    case Ast.QSelect{sq}:
      match sq:
        case Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, _}:
          Ast.QSelect{Ast.SelectQuery{distinct, from, joins, items, filter, order_by, limit, Some{off}}}
    case Ast.QInsert{table, cols, source, conflict, returning}:
      Ast.QInsert{table, cols, source, conflict, returning}
    case Ast.QUpdate{table, sets, filter, returning}:
      Ast.QUpdate{table, sets, filter, returning}
    case Ast.QDelete{table, filter, returning}:
      Ast.QDelete{table, filter, returning}
    case Ast.QWith{name, cte, body}:
      Ast.QWith{name, cte, with_offset(body, off)}
    case Ast.QRaw{sql, params}:
      Ast.QRaw{sql, params}

def with_offset_nat(q: Ast.Query, n: Nat) -> Ast.Query:
  with_offset(q, param_nat(n))

def on_conflict_do_nothing(q: Ast.Query, target: List<&2, String>) -> Ast.Query:
  match q:
    case Ast.QInsert{table, cols, source, _, returning}:
      Ast.QInsert{table, cols, source, Ast.DoNothing{target}, returning}
    case Ast.QSelect{sq}:
      Ast.QSelect{sq}
    case Ast.QUpdate{table, sets, filter, returning}:
      Ast.QUpdate{table, sets, filter, returning}
    case Ast.QDelete{table, filter, returning}:
      Ast.QDelete{table, filter, returning}
    case Ast.QWith{name, cte, body}:
      Ast.QWith{name, cte, on_conflict_do_nothing(body, target)}
    case Ast.QRaw{sql, params}:
      Ast.QRaw{sql, params}

def on_conflict_do_update(q: Ast.Query, target: List<&2, String>, sets: List<&2, Ast.Assign>) -> Ast.Query:
  match q:
    case Ast.QInsert{table, cols, source, _, returning}:
      Ast.QInsert{table, cols, source, Ast.DoUpdate{target, sets}, returning}
    case Ast.QSelect{sq}:
      Ast.QSelect{sq}
    case Ast.QUpdate{table, sets0, filter, returning}:
      Ast.QUpdate{table, sets0, filter, returning}
    case Ast.QDelete{table, filter, returning}:
      Ast.QDelete{table, filter, returning}
    case Ast.QWith{name, cte, body}:
      Ast.QWith{name, cte, on_conflict_do_update(body, target, sets)}
    case Ast.QRaw{sql, params}:
      Ast.QRaw{sql, params}

def returning(q: Ast.Query, cols: List<&2, String>) -> Ast.Query:
  match q:
    case Ast.QInsert{table, cols0, source, conflict, _}:
      Ast.QInsert{table, cols0, source, conflict, cols}
    case Ast.QUpdate{table, sets, filter, _}:
      Ast.QUpdate{table, sets, filter, cols}
    case Ast.QDelete{table, filter, _}:
      Ast.QDelete{table, filter, cols}
    case Ast.QSelect{sq}:
      Ast.QSelect{sq}
    case Ast.QWith{name, cte, body}:
      Ast.QWith{name, cte, returning(body, cols)}
    case Ast.QRaw{sql, params}:
      Ast.QRaw{sql, params}

# Compilation
# -----------

def compile(q: Ast.Query) -> Ast.SqlStmt:
  Compile.compile(q)

def compile_all(qs: List<&2, Ast.Query>) -> List<&2, Ast.SqlStmt>:
  Compile.compile_all(qs)

def par_compile_all(qs: List<&2, Ast.Query>) -> List<&2, Ast.SqlStmt>:
  Compile.par_compile_all(qs)

def quote_ident(name: String) -> String:
  Compile.quote_ident(name)

def quote_lit(value: String) -> String:
  Compile.quote_lit(value)

def stmt_sql(s: Ast.SqlStmt) -> String:
  Compile.stmt_sql(s)

def stmt_params(s: Ast.SqlStmt) -> List<&2, Ast.Val>:
  Compile.stmt_params(s)
