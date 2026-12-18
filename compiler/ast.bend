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
  OpConcat{}

type CastType is Data:
  CastText{}
  CastInteger{}
  CastReal{}
  CastBlob{}

type OrderDir is Data:
  Asc{}
  Desc{}

type OrderBy is Data:
  OrderBy{col: String, dir: OrderDir}

type JoinKind is Data:
  JoinInner{}
  JoinLeft{}

type RaiseAction is Data:
  RaiseIgnore{}
  RaiseRollback{msg: String}
  RaiseAbort{msg: String}
  RaiseFail{msg: String}

# Scalar and aggregate SQL expressions. Direct structural recursion (no
# nested Expr lists or mutual cycles) keeps compilation fast and proofs simple.
type Expr is Data:
  EParam{val: Val}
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
  ESum{expr: Expr}
  EAvg{expr: Expr}
  ECount{expr: Expr}
  ECountDistinct{expr: Expr}
  ECountAll{}
  ELength{expr: Expr}
  ELower{expr: Expr}
  EUpper{expr: Expr}
  ECase{cond: Expr, then_e: Expr, else_e: Expr}
  ECast{expr: Expr, cast_type: CastType}
  EJsonValid{expr: Expr}
  EJsonExtract{doc: Expr, path: String}

type Join is Data:
  Join{kind: JoinKind, table: String, on: Expr}
  JoinAlias{kind: JoinKind, table: String, alias: String, on: Expr}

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

# Top-level WHERE predicates: scalar expressions, boolean combinations, and
# subquery comparisons (scalar subquery cmp, tuple equality).
type Pred is Data:
  PExpr{expr: Expr}
  PAnd{left: Pred, right: Pred}
  POr{left: Pred, right: Pred}
  PSubCmp{op: BinOp, sub: SubQuery, rhs: Expr}
  PTupleEq{cols: List<&2, String>, sub: SubQuery}
  PExists{sub: SubQuery}
  PNotExists{sub: SubQuery}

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

type Query is Data:
  QSelect{q: SelectQuery}
  QSelectEx{
    q: SelectQuery,
    from_alias: Maybe<&2, String>,
    group_by: List<&2, String>,
    having: Maybe<&2, Pred>
  }
  QUnion{all: Bool, left: Query, right: Query}
  QInsert{
    table: String,
    cols: List<&2, String>,
    source: InsertSource,
    conflict: Conflict,
    returning: List<&2, String>
  }
  QUpdate{
    table: String,
    sets: List<&2, Assign>,
    filter: Maybe<&2, Pred>,
    returning: List<&2, String>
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
  QRaw{sql: String, params: List<&2, Val>}

type SqlStmt is Data:
  SqlStmt{sql: String, params: List<&2, Val>}
