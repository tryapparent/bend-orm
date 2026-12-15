import Base
import ./ast.bend as Ast

# Strongly typed table & column descriptors (Drizzle / Kysely inspired).
# Define each table and its columns once; the same column value works for
# SELECT, WHERE, INSERT, UPDATE, ORDER BY, ON CONFLICT, and Decode row reads,
# making column-type mismatches (e.g. comparing a NatCol to a String) a
# compile-time error.

type Table is Data:
  Table{name: String, pk: List<&2, String>}

type TextCol is Data:
  TextCol{table: String, name: String}

type NatCol is Data:
  NatCol{table: String, name: String}

type U32Col is Data:
  U32Col{table: String, name: String}

type BoolCol is Data:
  BoolCol{table: String, name: String}

def table(name: String, pk: List<&2, String>) -> Table:
  Table{name, pk}

def table_name(t: Table) -> String:
  match t:
    case Table{name, _}: name

def table_pk(t: Table) -> List<&2, String>:
  match t:
    case Table{_, pk}: pk

def text_col(t: Table, name: String) -> TextCol:
  TextCol{table_name(t), name}

def nat_col(t: Table, name: String) -> NatCol:
  NatCol{table_name(t), name}

def u32_col(t: Table, name: String) -> U32Col:
  U32Col{table_name(t), name}

def bool_col(t: Table, name: String) -> BoolCol:
  BoolCol{table_name(t), name}

def text_col_name(c: TextCol) -> String:
  match c:
    case TextCol{_, n}: n

def nat_col_name(c: NatCol) -> String:
  match c:
    case NatCol{_, n}: n

def u32_col_name(c: U32Col) -> String:
  match c:
    case U32Col{_, n}: n

def bool_col_name(c: BoolCol) -> String:
  match c:
    case BoolCol{_, n}: n

# Column -> Expr helpers
# ----------------------

def t_col(c: TextCol) -> Ast.Expr:
  Ast.ECol{text_col_name(c)}

def n_col(c: NatCol) -> Ast.Expr:
  Ast.ECol{nat_col_name(c)}

def u_col(c: U32Col) -> Ast.Expr:
  Ast.ECol{u32_col_name(c)}

def b_col(c: BoolCol) -> Ast.Expr:
  Ast.ECol{bool_col_name(c)}

def t_qual(c: TextCol) -> Ast.Expr:
  match c:
    case TextCol{t, n}: Ast.EQual{t, n}

def n_qual(c: NatCol) -> Ast.Expr:
  match c:
    case NatCol{t, n}: Ast.EQual{t, n}

def u_qual(c: U32Col) -> Ast.Expr:
  match c:
    case U32Col{t, n}: Ast.EQual{t, n}

def b_qual(c: BoolCol) -> Ast.Expr:
  match c:
    case BoolCol{t, n}: Ast.EQual{t, n}

def t_excluded(c: TextCol) -> Ast.Expr:
  Ast.EExcluded{text_col_name(c)}

def n_excluded(c: NatCol) -> Ast.Expr:
  Ast.EExcluded{nat_col_name(c)}

def u_excluded(c: U32Col) -> Ast.Expr:
  Ast.EExcluded{u32_col_name(c)}

def b_excluded(c: BoolCol) -> Ast.Expr:
  Ast.EExcluded{bool_col_name(c)}

# Typed predicates
# ----------------

def t_eq(c: TextCol, v: String) -> Ast.Expr:
  Ast.EBin{Ast.OpEq{}, t_col(c), Ast.EParam{Ast.VText{v}}}

def t_ne(c: TextCol, v: String) -> Ast.Expr:
  Ast.EBin{Ast.OpNe{}, t_col(c), Ast.EParam{Ast.VText{v}}}

def t_is_null(c: TextCol) -> Ast.Expr:
  Ast.EIsNull{t_col(c)}

def t_is_not_null(c: TextCol) -> Ast.Expr:
  Ast.EIsNotNull{t_col(c)}

def n_eq(c: NatCol, v: Nat) -> Ast.Expr:
  Ast.EBin{Ast.OpEq{}, n_col(c), Ast.EParam{Ast.VNat{v}}}

def n_ne(c: NatCol, v: Nat) -> Ast.Expr:
  Ast.EBin{Ast.OpNe{}, n_col(c), Ast.EParam{Ast.VNat{v}}}

def n_lt(c: NatCol, v: Nat) -> Ast.Expr:
  Ast.EBin{Ast.OpLt{}, n_col(c), Ast.EParam{Ast.VNat{v}}}

def n_le(c: NatCol, v: Nat) -> Ast.Expr:
  Ast.EBin{Ast.OpLe{}, n_col(c), Ast.EParam{Ast.VNat{v}}}

def n_gt(c: NatCol, v: Nat) -> Ast.Expr:
  Ast.EBin{Ast.OpGt{}, n_col(c), Ast.EParam{Ast.VNat{v}}}

def n_ge(c: NatCol, v: Nat) -> Ast.Expr:
  Ast.EBin{Ast.OpGe{}, n_col(c), Ast.EParam{Ast.VNat{v}}}

def n_is_null(c: NatCol) -> Ast.Expr:
  Ast.EIsNull{n_col(c)}

def n_is_not_null(c: NatCol) -> Ast.Expr:
  Ast.EIsNotNull{n_col(c)}

def u_eq(c: U32Col, v: U32) -> Ast.Expr:
  Ast.EBin{Ast.OpEq{}, u_col(c), Ast.EParam{Ast.VU32{v}}}

def u_le(c: U32Col, v: U32) -> Ast.Expr:
  Ast.EBin{Ast.OpLe{}, u_col(c), Ast.EParam{Ast.VU32{v}}}

def u_ge(c: U32Col, v: U32) -> Ast.Expr:
  Ast.EBin{Ast.OpGe{}, u_col(c), Ast.EParam{Ast.VU32{v}}}

def t_eq_col(a: TextCol, b: TextCol) -> Ast.Expr:
  Ast.EBin{Ast.OpEq{}, t_qual(a), t_qual(b)}

def n_eq_col(a: NatCol, b: NatCol) -> Ast.Expr:
  Ast.EBin{Ast.OpEq{}, n_qual(a), n_qual(b)}

def t_sel_qual(c: TextCol) -> Ast.SelectItem:
  Ast.SelItem{t_qual(c), None{}}

def n_sel_qual(c: NatCol) -> Ast.SelectItem:
  Ast.SelItem{n_qual(c), None{}}

def u_sel_qual(c: U32Col) -> Ast.SelectItem:
  Ast.SelItem{u_qual(c), None{}}

def b_eq(c: BoolCol, v: Bool) -> Ast.Expr:
  Ast.EBin{Ast.OpEq{}, b_col(c), Ast.EParam{Ast.VBool{v}}}

# Typed INSERT fields
# -------------------

def t_field(c: TextCol, v: String) -> Ast.Field:
  Ast.Field{text_col_name(c), Ast.EParam{Ast.VText{v}}}

def t_field_maybe(c: TextCol, m: Maybe<&2, String>) -> Ast.Field:
  match m:
    case None{}: Ast.Field{text_col_name(c), Ast.EParam{Ast.VNull{}}}
    case Some{v}: Ast.Field{text_col_name(c), Ast.EParam{Ast.VText{v}}}

def t_field_expr(c: TextCol, e: Ast.Expr) -> Ast.Field:
  Ast.Field{text_col_name(c), e}

def n_field(c: NatCol, v: Nat) -> Ast.Field:
  Ast.Field{nat_col_name(c), Ast.EParam{Ast.VNat{v}}}

def n_field_maybe(c: NatCol, m: Maybe<&2, Nat>) -> Ast.Field:
  match m:
    case None{}: Ast.Field{nat_col_name(c), Ast.EParam{Ast.VNull{}}}
    case Some{v}: Ast.Field{nat_col_name(c), Ast.EParam{Ast.VNat{v}}}

def n_field_expr(c: NatCol, e: Ast.Expr) -> Ast.Field:
  Ast.Field{nat_col_name(c), e}

def u_field(c: U32Col, v: U32) -> Ast.Field:
  Ast.Field{u32_col_name(c), Ast.EParam{Ast.VU32{v}}}

def u_field_maybe(c: U32Col, m: Maybe<&2, U32>) -> Ast.Field:
  match m:
    case None{}: Ast.Field{u32_col_name(c), Ast.EParam{Ast.VNull{}}}
    case Some{v}: Ast.Field{u32_col_name(c), Ast.EParam{Ast.VU32{v}}}

def b_field(c: BoolCol, v: Bool) -> Ast.Field:
  Ast.Field{bool_col_name(c), Ast.EParam{Ast.VBool{v}}}

def b_field_maybe(c: BoolCol, m: Maybe<&2, Bool>) -> Ast.Field:
  match m:
    case None{}: Ast.Field{bool_col_name(c), Ast.EParam{Ast.VNull{}}}
    case Some{v}: Ast.Field{bool_col_name(c), Ast.EParam{Ast.VBool{v}}}

# Typed UPDATE / ON CONFLICT SET assignments
# ------------------------------------------

def t_set(c: TextCol, v: String) -> Ast.Assign:
  Ast.Assign{text_col_name(c), Ast.EParam{Ast.VText{v}}}

def t_set_maybe(c: TextCol, m: Maybe<&2, String>) -> Ast.Assign:
  match m:
    case None{}: Ast.Assign{text_col_name(c), Ast.EParam{Ast.VNull{}}}
    case Some{v}: Ast.Assign{text_col_name(c), Ast.EParam{Ast.VText{v}}}

def t_set_expr(c: TextCol, e: Ast.Expr) -> Ast.Assign:
  Ast.Assign{text_col_name(c), e}

def t_set_excluded(c: TextCol) -> Ast.Assign:
  +n : String = text_col_name(c)
  Ast.Assign{n, Ast.EExcluded{n}}

def n_set(c: NatCol, v: Nat) -> Ast.Assign:
  Ast.Assign{nat_col_name(c), Ast.EParam{Ast.VNat{v}}}

def n_set_maybe(c: NatCol, m: Maybe<&2, Nat>) -> Ast.Assign:
  match m:
    case None{}: Ast.Assign{nat_col_name(c), Ast.EParam{Ast.VNull{}}}
    case Some{v}: Ast.Assign{nat_col_name(c), Ast.EParam{Ast.VNat{v}}}

def n_set_expr(c: NatCol, e: Ast.Expr) -> Ast.Assign:
  Ast.Assign{nat_col_name(c), e}

def n_set_excluded(c: NatCol) -> Ast.Assign:
  +n : String = nat_col_name(c)
  Ast.Assign{n, Ast.EExcluded{n}}

def u_set(c: U32Col, v: U32) -> Ast.Assign:
  Ast.Assign{u32_col_name(c), Ast.EParam{Ast.VU32{v}}}

def u_set_maybe(c: U32Col, m: Maybe<&2, U32>) -> Ast.Assign:
  match m:
    case None{}: Ast.Assign{u32_col_name(c), Ast.EParam{Ast.VNull{}}}
    case Some{v}: Ast.Assign{u32_col_name(c), Ast.EParam{Ast.VU32{v}}}

def u_set_excluded(c: U32Col) -> Ast.Assign:
  +n : String = u32_col_name(c)
  Ast.Assign{n, Ast.EExcluded{n}}

def b_set(c: BoolCol, v: Bool) -> Ast.Assign:
  Ast.Assign{bool_col_name(c), Ast.EParam{Ast.VBool{v}}}

def b_set_maybe(c: BoolCol, m: Maybe<&2, Bool>) -> Ast.Assign:
  match m:
    case None{}: Ast.Assign{bool_col_name(c), Ast.EParam{Ast.VNull{}}}
    case Some{v}: Ast.Assign{bool_col_name(c), Ast.EParam{Ast.VBool{v}}}

# Typed SELECT items & ORDER BY
# -----------------------------

def t_sel(c: TextCol) -> Ast.SelectItem:
  Ast.SelItem{t_col(c), None{}}

def t_sel_as(c: TextCol, alias: String) -> Ast.SelectItem:
  Ast.SelItem{t_col(c), Some{alias}}

def n_sel(c: NatCol) -> Ast.SelectItem:
  Ast.SelItem{n_col(c), None{}}

def n_sel_as(c: NatCol, alias: String) -> Ast.SelectItem:
  Ast.SelItem{n_col(c), Some{alias}}

def u_sel(c: U32Col) -> Ast.SelectItem:
  Ast.SelItem{u_col(c), None{}}

def u_sel_as(c: U32Col, alias: String) -> Ast.SelectItem:
  Ast.SelItem{u_col(c), Some{alias}}

def b_sel(c: BoolCol) -> Ast.SelectItem:
  Ast.SelItem{b_col(c), None{}}

def t_asc(c: TextCol) -> Ast.OrderBy:
  Ast.OrderBy{text_col_name(c), Ast.Asc{}}

def t_desc(c: TextCol) -> Ast.OrderBy:
  Ast.OrderBy{text_col_name(c), Ast.Desc{}}

def n_asc(c: NatCol) -> Ast.OrderBy:
  Ast.OrderBy{nat_col_name(c), Ast.Asc{}}

def n_desc(c: NatCol) -> Ast.OrderBy:
  Ast.OrderBy{nat_col_name(c), Ast.Desc{}}

def u_asc(c: U32Col) -> Ast.OrderBy:
  Ast.OrderBy{u32_col_name(c), Ast.Asc{}}

def u_desc(c: U32Col) -> Ast.OrderBy:
  Ast.OrderBy{u32_col_name(c), Ast.Desc{}}
