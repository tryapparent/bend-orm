import Base

# Typed SQL parameter values. User data enters SQL through Val so the
# compiler emits positional placeholders (?1, ?2, ...) instead of
# interpolating strings.
type Val is Data:
  VNull{}
  VText{value: String}
  VNat{value: Nat}
  VInt{neg: Bool, mag: Nat}
  VU32{value: U32}
  VBool{value: Bool}

# Static SQL literals used in DDL DEFAULT clauses, CHECK constraints, and
# partial index WHERE predicates (where SQLite forbids bind parameters).
type Lit is Data:
  LNull{}
  LText{value: String}
  LNat{value: Nat}
  LInt{neg: Bool, mag: Nat}
  LNum{digits: String}

type BinOp is Data:
  OpEq{}
  OpNe{}
  OpLt{}
  OpLe{}
  OpGt{}
  OpGe{}
  OpAnd{}
  OpOr{}
  OpAdd{}
  OpSub{}
  OpLike{}
  OpGlob{}
  OpNotGlob{}
  OpConcat{}
  OpIs{}
  OpIsNot{}

type CastType is Data:
  CastText{}
  CastInteger{}
  CastReal{}
  CastBlob{}

type OrderDir is Data:
  Asc{}
  Desc{}

type RaiseAction is Data:
  RaiseIgnore{}
  RaiseRollback{msg: String}
  RaiseAbort{msg: String}
  RaiseFail{msg: String}

# Scalar and aggregate SQL expressions. Direct structural recursion (no
# nested Expr lists or mutual cycles) keeps compilation fast and proofs simple.
type Expr is Data:
  EParam{val: Val}
  EParamAt{slot: U32}
  ECol{name: String}
  EQual{table: String, col: String}
  EExcluded{col: String}
  ENew{col: String}
  EOld{col: String}
  ERaise{action: RaiseAction}
  ELitNull{}
  ELitText{value: String}
  ELitNat{value: Nat}
  ELitInt{neg: Bool, mag: Nat}
  ELitNum{digits: String}
  EBin{op: BinOp, left: Expr, right: Expr}
  ENot{expr: Expr}
  EBetween{expr: Expr, low: Expr, high: Expr}
  EIsNull{expr: Expr}
  EIsNotNull{expr: Expr}
  EIn{expr: Expr, vals: List<&2, Val>}
  ENotIn{expr: Expr, vals: List<&2, Val>}
  EInLit{expr: Expr, lits: List<&2, Lit>}
  ENotInLit{expr: Expr, lits: List<&2, Lit>}
  ECoalesce{a: Expr, b: Expr}
  ENullIf{a: Expr, b: Expr}
  EMax{a: Expr, b: Expr}
  EMin{a: Expr, b: Expr}
  EMaxAgg{expr: Expr}
  EMinAgg{expr: Expr}
  ESum{expr: Expr}
  EAvg{expr: Expr}
  ECount{expr: Expr}
  ECountDistinct{expr: Expr}
  ECountAll{}
  ELength{expr: Expr}
  ELower{expr: Expr}
  EUpper{expr: Expr}
  ESubstr{expr: Expr, start: Expr}
  ESubstrLen{expr: Expr, start: Expr, len: Expr}
  ECase{cond: Expr, then_e: Expr, else_e: Expr}
  ECaseOpt{cond: Expr, then_e: Expr}
  ECast{expr: Expr, cast_type: CastType}
  EJsonValid{expr: Expr}
  EJsonExtract{doc: Expr, path: String}
  EJsonType{expr: Expr}
  EJsonTypePath{expr: Expr, path: String}
  EJsonArrayLength{expr: Expr}
  EJsonGroupArray{expr: Expr}
  EJsonObj{inner: Expr}
  EJsonPair1{key: String, val: Expr}
  EJsonPairCons{key: String, val: Expr, rest: Expr}
  EChanges{}
  EStar{}

type OrderBy is Data:
  OrderBy{col: String, dir: OrderDir}
  OrderByExpr{expr: Expr, dir: OrderDir}

type JoinKind is Data:
  JoinInner{}
  JoinLeft{}

type Join is Data:
  Join{kind: JoinKind, table: String, on: Expr}
  JoinAlias{kind: JoinKind, table: String, alias: String, on: Expr}
  JoinUsing{kind: JoinKind, table: String, alias: Maybe<&2, String>, cols: List<&2, String>}

type FromSource is Data:
  FromTable{name: String, alias: Maybe<&2, String>}
  FromJsonEach{arg: Expr, alias: Maybe<&2, String>}

type SelectItem is Data:
  SelItem{expr: Expr, alias: Maybe<&2, String>}

# A SELECT subquery whose WHERE clause uses scalar Exprs.
type SubQuery is Data:
  SubQuery{
    from: Maybe<&2, String>,
    items: List<&2, SelectItem>,
    filter: Maybe<&2, Expr>,
    order_by: List<&2, OrderBy>,
    limit: Maybe<&2, Expr>
  }

# Level-1 subquery with FromSource, joins, GROUP BY, and HAVING.
type SubQuery1 is Data:
  SubQuery1{
    distinct: Bool,
    from: Maybe<&2, FromSource>,
    joins: List<&2, Join>,
    items: List<&2, SelectItem>,
    filter: Maybe<&2, Expr>,
    group_by: List<&2, String>,
    having: Maybe<&2, Expr>,
    order_by: List<&2, OrderBy>,
    limit: Maybe<&2, Expr>
  }

type SubCte is Data:
  SubCte{name: String, query: SubQuery1}

# Predicates inside a Level-2 subquery (supports nested EXISTS/IN over SubQuery1).
type SubPred is Data:
  SpExpr{expr: Expr}
  SpAnd{left: SubPred, right: SubPred}
  SpOr{left: SubPred, right: SubPred}
  SpNot{pred: SubPred}
  SpExists{sub: SubQuery1}
  SpNotExists{sub: SubQuery1}
  SpInSub{expr: Expr, sub: SubQuery1}
  SpNotInSub{expr: Expr, sub: SubQuery1}
  SpSubCmp{op: BinOp, sub: SubQuery1, rhs: Expr}

# Level-2 subquery with CTEs and nested SubPred filters.
type SubQuery2 is Data:
  SubQuery2{
    distinct: Bool,
    ctes: List<&2, SubCte>,
    from: Maybe<&2, FromSource>,
    joins: List<&2, Join>,
    items: List<&2, SelectItem>,
    filter: Maybe<&2, SubPred>,
    group_by: List<&2, String>,
    having: Maybe<&2, SubPred>,
    order_by: List<&2, OrderBy>,
    limit: Maybe<&2, Expr>
  }

# Scalar expression that may embed SubQuery2 nodes (e.g. balance arithmetic,
# json_object with EXISTS fields). Directly recursive on SubExpr.
type SubExpr is Data:
  SeExpr{expr: Expr}
  SeSub{sub: SubQuery2}
  SeCoalesce{a: SubExpr, b: SubExpr}
  SeBin{op: BinOp, left: SubExpr, right: SubExpr}
  SeExists{sub: SubQuery2}
  SeNotExists{sub: SubQuery2}
  SeJsonGroupArray{inner: SubExpr}
  SeJsonObj{inner: SubExpr}
  SeJsonPair1{key: String, val: SubExpr}
  SeJsonPairCons{key: String, val: SubExpr, rest: SubExpr}

type RichSelectItem is Data:
  RichSel{expr: SubExpr, alias: Maybe<&2, String>}

type RichOrderBy is Data:
  ROrdCol{col: String, dir: OrderDir}
  ROrdExpr{expr: Expr, dir: OrderDir}
  ROrdExists{sub: SubQuery1, dir: OrderDir}

# Top-level WHERE predicates: scalar expressions, boolean combinations, and
# subquery comparisons (scalar subquery cmp, tuple equality, EXISTS, IN).
type Pred is Data:
  PExpr{expr: Expr}
  PSubExpr{expr: SubExpr}
  PAnd{left: Pred, right: Pred}
  POr{left: Pred, right: Pred}
  PNot{pred: Pred}
  PSubCmp{op: BinOp, sub: SubQuery, rhs: Expr}
  PTupleEq{cols: List<&2, String>, sub: SubQuery}
  PExists{sub: SubQuery}
  PNotExists{sub: SubQuery}
  PExists2{sub: SubQuery2}
  PNotExists2{sub: SubQuery2}
  PInSub{expr: Expr, sub: SubQuery}
  PInSub2{expr: Expr, sub: SubQuery2}
  PNotInSub2{expr: Expr, sub: SubQuery2}

type SelectQuery is Data:
  SelectQuery{
    distinct: Bool,
    from: Maybe<&2, String>,
    joins: List<&2, Join>,
    items: List<&2, SelectItem>,
    filter: Maybe<&2, Pred>,
    order_by: List<&2, OrderBy>,
    limit: Maybe<&2, Expr>,
    offset: Maybe<&2, Expr>
  }

type Assign is Data:
  Assign{col: String, expr: Expr}
  AssignSub{col: String, sub: SubQuery1}

type Field is Data:
  Field{col: String, expr: Expr}

type InsertSource is Data:
  InsValues{exprs: List<&2, Expr>}
  InsMultiValues{rows: List<&2, List<&2, Expr>>}
  InsSelect{sub: SelectQuery}

type Conflict is Data:
  NoConflict{}
  DoNothing{target: List<&2, String>}
  DoUpdate{target: List<&2, String>, sets: List<&2, Assign>}
  DoUpdateWhere{target: List<&2, String>, target_where: Expr, sets: List<&2, Assign>}
  DoUpdateSetWhere{target: List<&2, String>, sets: List<&2, Assign>, set_where: Pred}

type Query is Data:
  QSelect{q: SelectQuery}
  QSelectEx{
    q: SelectQuery,
    from_alias: Maybe<&2, String>,
    group_by: List<&2, String>,
    having: Maybe<&2, Pred>
  }
  QSelectRich{
    distinct: Bool,
    from: Maybe<&2, FromSource>,
    joins: List<&2, Join>,
    items: List<&2, RichSelectItem>,
    filter: Maybe<&2, Pred>,
    group_by: List<&2, String>,
    having: Maybe<&2, Pred>,
    order_by: List<&2, RichOrderBy>,
    limit: Maybe<&2, Expr>,
    offset: Maybe<&2, Expr>
  }
  QSelectFrom{
    inner: Query,
    alias: Maybe<&2, String>,
    joins: List<&2, Join>,
    items: List<&2, RichSelectItem>,
    filter: Maybe<&2, Pred>,
    group_by: List<&2, String>,
    having: Maybe<&2, Pred>,
    order_by: List<&2, RichOrderBy>,
    limit: Maybe<&2, Expr>
  }
  QSelectExists{query: Query, alias: Maybe<&2, String>}
  QUnion{all: Bool, left: Query, right: Query}
  QInsert{
    table: String,
    cols: List<&2, String>,
    source: InsertSource,
    conflict: Conflict,
    returning: List<&2, String>
  }
  QInsertQuery{
    table: String,
    cols: List<&2, String>,
    source: Query,
    conflict: Conflict,
    returning: List<&2, SelectItem>
  }
  QInsertValsRet{
    table: String,
    cols: List<&2, String>,
    exprs: List<&2, Expr>,
    conflict: Conflict,
    returning: List<&2, SelectItem>
  }
  QUpdate{
    table: String,
    sets: List<&2, Assign>,
    filter: Maybe<&2, Pred>,
    returning: List<&2, String>
  }
  QUpdateEx{
    table: String,
    alias: Maybe<&2, String>,
    sets: List<&2, Assign>,
    filter: Maybe<&2, Pred>,
    returning: List<&2, SelectItem>
  }
  QDelete{
    table: String,
    filter: Maybe<&2, Pred>,
    returning: List<&2, String>
  }
  QWith{
    name: String,
    cte: SelectQuery,
    body: Query
  }
  QWithQuery{
    name: String,
    cte: Query,
    body: Query
  }
  QWithNext{
    name: String,
    cte: Query,
    body: Query
  }
  QRaw{sql: String, params: List<&2, Val>}

type SqlStmt is Data:
  SqlStmt{sql: String, params: List<&2, Val>}

# Pure SQLite token/clause rendering helpers (no parameter state).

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

def is_digit_u32(+c: U32) -> Bool:
  Bool.and(((c >= 48 : U32) : Bool), ((c <= 57 : U32) : Bool))

def is_ascii_digit(ch: Char) -> Bool:
  is_digit_u32(Char.to_u32(ch))

def filter_digit_step(ok: Bool, ch: Char, tail: String) -> String:
  match ok:
    case True{}: SCon{ch, tail}
    case False{}: tail

def filter_digits(s: String) -> String:
  match s:
    case SNil{}: ""
    case SCon{+ch, rest}:
      filter_digit_step(is_ascii_digit(ch), ch, filter_digits(rest))

def finish_digits(neg: Bool, ds: String) -> String:
  match neg ds:
    case True{} SNil{}: "0"
    case False{} SNil{}: "0"
    case True{} SCon{c, rest}: SCon{'-', SCon{c, rest}}
    case False{} SCon{c, rest}: SCon{c, rest}

def sanitize_sign_step(is_neg: Bool, ch: Char, rest: String) -> String:
  match is_neg:
    case True{}: finish_digits(True{}, filter_digits(rest))
    case False{}: finish_digits(False{}, filter_digits(SCon{ch, rest}))

def sanitize_int_digits(s: String) -> String:
  match s:
    case SNil{}: "0"
    case SCon{+ch, rest}:
      sanitize_sign_step(Char.is_eq(ch, '-'), ch, rest)

def u32_dec_step(fuel: Nat, is_zero: Bool, +x: U32, acc: String) -> String:
  match fuel is_zero:
    case 0n _: acc
    case _ True{}: acc
    case Succ{p} False{}:
      u32_dec_step(p, (((x / 10 : U32) < 1 : U32) : Bool), (x / 10 : U32), SCon{Char.from_u32((48 + (x % 10 : U32) : U32)), acc})

def u32_show_nz(is_zero: Bool, +x: U32) -> String:
  match is_zero:
    case True{}: "0"
    case False{}: u32_dec_step(10n, False{}, x, "")

def u32_show(+x: U32) -> String:
  u32_show_nz(((x < 1 : U32) : Bool), x)

def render_signed_nat(neg: Bool, mag: Nat) -> String:
  match neg:
    case False{}: Nat.show(mag)
    case True{}:
      match mag:
        case 0n: "0"
        case Succ{p}: "-" ++ Nat.show(Succ{p})

def render_lit(lit: Lit) -> String:
  match lit:
    case LNull{}: "NULL"
    case LText{v}: quote_lit(v)
    case LNat{n}: Nat.show(n)
    case LInt{neg, mag}: render_signed_nat(neg, mag)
    case LNum{ds}: sanitize_int_digits(ds)

def render_lits(lits: List<&2, Lit>) -> List<&2, String>:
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

def render_op(op: BinOp) -> String:
  match op:
    case OpEq{}: " = "
    case OpNe{}: " <> "
    case OpLt{}: " < "
    case OpLe{}: " <= "
    case OpGt{}: " > "
    case OpGe{}: " >= "
    case OpAnd{}: " AND "
    case OpOr{}: " OR "
    case OpAdd{}: " + "
    case OpSub{}: " - "
    case OpLike{}: " LIKE "
    case OpGlob{}: " GLOB "
    case OpNotGlob{}: " NOT GLOB "
    case OpConcat{}: " || "
    case OpIs{}: " IS "
    case OpIsNot{}: " IS NOT "

def render_cast_type(ct: CastType) -> String:
  match ct:
    case CastText{}: "TEXT"
    case CastInteger{}: "INTEGER"
    case CastReal{}: "REAL"
    case CastBlob{}: "BLOB"

def render_raise(act: RaiseAction) -> String:
  match act:
    case RaiseIgnore{}: "RAISE(IGNORE)"
    case RaiseRollback{msg}: "RAISE(ROLLBACK, " ++ quote_lit(msg) ++ ")"
    case RaiseAbort{msg}: "RAISE(ABORT, " ++ quote_lit(msg) ++ ")"
    case RaiseFail{msg}: "RAISE(FAIL, " ++ quote_lit(msg) ++ ")"

def render_group_clause(cols: List<&2, String>) -> String:
  match cols:
    case Nil{}: ""
    case Con{c, rest}: " GROUP BY " ++ join_idents(Con{c, rest})

def render_union_kw(all: Bool) -> String:
  match all:
    case True{}: " UNION ALL "
    case False{}: " UNION "

def render_join_kind(k: JoinKind) -> String:
  match k:
    case JoinInner{}: " INNER JOIN "
    case JoinLeft{}: " LEFT JOIN "

def render_distinct(d: Bool) -> String:
  match d:
    case True{}: "DISTINCT "
    case False{}: ""

def render_dir(dir: OrderDir) -> String:
  match dir:
    case Asc{}: " ASC"
    case Desc{}: " DESC"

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

def render_in_empty(neg: Bool) -> String:
  match neg:
    case True{}: "(1 = 1)"
    case False{}: "(0 = 1)"

def render_in_op(neg: Bool) -> String:
  match neg:
    case True{}: " NOT IN ("
    case False{}: " IN ("

def render_in_lits(neg: Bool, lhs_sql: String, lits: List<&2, Lit>) -> String:
  match lits:
    case Nil{}: render_in_empty(neg)
    case Con{l, rest}:
      "(" ++ lhs_sql ++ render_in_op(neg) ++ String.join(render_lits(Con{l, rest}), ", ") ++ "))"
