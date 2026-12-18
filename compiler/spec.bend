import Base
import ./ast.bend as Ast
import ./compile.bend as Compile
import ./ddl.bend as Ddl
import ./migrate.bend as Mig
import ./schema.bend as S

# Single-source-of-truth declarative schema model.
# Define each table, column, constraint, and index ONCE as TableSpec / ColSpec /
# IndexSpec / SchemaSpec, then derive BOTH:
#   1. SQLite / Cloudflare D1 DDL (CREATE TABLE ... STRICT, CREATE INDEX ...), AND
#   2. Typed query handles (S.Table, S.TextCol, S.NatCol, S.U32Col, S.BoolCol).

type ColKind is Data:
  KText{}
  KNat{}
  KInt{}
  KU32{}
  KBool{}
  KReal{}
  KBlob{}

type ColSpec is Data:
  ColSpec{
    name: String,
    kind: ColKind,
    constraints: List<&2, Ddl.ColConstraint>
  }

type IndexSpec is Data:
  IndexSpec{
    name: String,
    unique: Bool,
    keys: List<&2, Ddl.IndexKey>,
    where_pred: Maybe<&2, Ast.Expr>
  }

type TriggerSpec is Data:
  TriggerSpec{
    name: String,
    timing: Ddl.TriggerTiming,
    event: Ddl.TriggerEvent,
    when_pred: Maybe<&2, Ast.Expr>,
    body: List<&2, Ddl.TriggerStmt>
  }

type TableSpec is Data:
  TableSpec{
    name: String,
    cols: List<&2, ColSpec>,
    constraints: List<&2, Ddl.TableConstraint>,
    indexes: List<&2, IndexSpec>,
    strict: Bool
  }

type SchemaSpec is Data:
  SchemaSpec{
    tables: List<&2, TableSpec>
  }

# Constructors
# ------------

def col_spec(name: String, kind: ColKind, constraints: List<&2, Ddl.ColConstraint>) -> ColSpec:
  ColSpec{name, kind, constraints}

def text_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> ColSpec:
  ColSpec{name, KText{}, constraints}

def nat_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> ColSpec:
  ColSpec{name, KNat{}, constraints}

def u32_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> ColSpec:
  ColSpec{name, KU32{}, constraints}

def bool_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> ColSpec:
  ColSpec{name, KBool{}, constraints}

def int_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> ColSpec:
  ColSpec{name, KInt{}, constraints}

def real_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> ColSpec:
  ColSpec{name, KReal{}, constraints}

def blob_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> ColSpec:
  ColSpec{name, KBlob{}, constraints}

def index(name: String, cols: List<&2, String>) -> IndexSpec:
  IndexSpec{name, False{}, Ddl.cols_to_index_keys(cols), None{}}

def unique_index(name: String, cols: List<&2, String>) -> IndexSpec:
  IndexSpec{name, True{}, Ddl.cols_to_index_keys(cols), None{}}

def partial_index(name: String, cols: List<&2, String>, where_pred: Ast.Expr) -> IndexSpec:
  IndexSpec{name, False{}, Ddl.cols_to_index_keys(cols), Some{where_pred}}

def partial_unique_index(name: String, cols: List<&2, String>, where_pred: Ast.Expr) -> IndexSpec:
  IndexSpec{name, True{}, Ddl.cols_to_index_keys(cols), Some{where_pred}}

def key_index(name: String, keys: List<&2, Ddl.IndexKey>) -> IndexSpec:
  IndexSpec{name, False{}, keys, None{}}

def unique_key_index(name: String, keys: List<&2, Ddl.IndexKey>) -> IndexSpec:
  IndexSpec{name, True{}, keys, None{}}

def partial_key_index(name: String, keys: List<&2, Ddl.IndexKey>, where_pred: Ast.Expr) -> IndexSpec:
  IndexSpec{name, False{}, keys, Some{where_pred}}

def partial_unique_key_index(name: String, keys: List<&2, Ddl.IndexKey>, where_pred: Ast.Expr) -> IndexSpec:
  IndexSpec{name, True{}, keys, Some{where_pred}}

def trigger_spec(
  name: String,
  timing: Ddl.TriggerTiming,
  event: Ddl.TriggerEvent,
  when_pred: Maybe<&2, Ast.Expr>,
  body: List<&2, Ddl.TriggerStmt>
) -> TriggerSpec:
  TriggerSpec{name, timing, event, when_pred, body}

def table_spec(
  name: String,
  cols: List<&2, ColSpec>,
  constraints: List<&2, Ddl.TableConstraint>,
  indexes: List<&2, IndexSpec>
) -> TableSpec:
  TableSpec{name, cols, constraints, indexes, True{}}

def table_spec_non_strict(
  name: String,
  cols: List<&2, ColSpec>,
  constraints: List<&2, Ddl.TableConstraint>,
  indexes: List<&2, IndexSpec>
) -> TableSpec:
  TableSpec{name, cols, constraints, indexes, False{}}

def schema_spec(tables: List<&2, TableSpec>) -> SchemaSpec:
  SchemaSpec{tables}

# Accessors
# ---------

def col_spec_name(c: ColSpec) -> String:
  match c:
    case ColSpec{name, _, _}: name

def col_spec_kind(c: ColSpec) -> ColKind:
  match c:
    case ColSpec{_, kind, _}: kind

def col_spec_constraints(c: ColSpec) -> List<&2, Ddl.ColConstraint>:
  match c:
    case ColSpec{_, _, cs}: cs

def index_spec_name(ix: IndexSpec) -> String:
  match ix:
    case IndexSpec{name, _, _, _}: name

def index_spec_unique(ix: IndexSpec) -> Bool:
  match ix:
    case IndexSpec{_, unique, _, _}: unique

def index_spec_cols(ix: IndexSpec) -> List<&2, String>:
  match ix:
    case IndexSpec{_, _, keys, _}: Ddl.index_keys_to_cols(keys)

def index_spec_keys(ix: IndexSpec) -> List<&2, Ddl.IndexKey>:
  match ix:
    case IndexSpec{_, _, keys, _}: keys

def index_spec_where(ix: IndexSpec) -> Maybe<&2, Ast.Expr>:
  match ix:
    case IndexSpec{_, _, _, wp}: wp

def table_spec_name(ts: TableSpec) -> String:
  match ts:
    case TableSpec{name, _, _, _, _}: name

def table_spec_cols(ts: TableSpec) -> List<&2, ColSpec>:
  match ts:
    case TableSpec{_, cols, _, _, _}: cols

def table_spec_constraints(ts: TableSpec) -> List<&2, Ddl.TableConstraint>:
  match ts:
    case TableSpec{_, _, cs, _, _}: cs

def table_spec_indexes(ts: TableSpec) -> List<&2, IndexSpec>:
  match ts:
    case TableSpec{_, _, _, ixs, _}: ixs

def table_spec_strict(ts: TableSpec) -> Bool:
  match ts:
    case TableSpec{_, _, _, _, strict}: strict

def schema_spec_tables(s: SchemaSpec) -> List<&2, TableSpec>:
  match s:
    case SchemaSpec{tables}: tables

# Derivation 1: SQLite / Cloudflare D1 DDL
# ----------------------------------------

def col_kind_to_ddl_type(k: ColKind) -> Ddl.ColType:
  match k:
    case KText{}: Ddl.TText{}
    case KNat{}: Ddl.TInteger{}
    case KInt{}: Ddl.TInteger{}
    case KU32{}: Ddl.TInteger{}
    case KBool{}: Ddl.TInteger{}
    case KReal{}: Ddl.TReal{}
    case KBlob{}: Ddl.TBlob{}

def col_spec_to_ddl(c: ColSpec) -> Ddl.ColDef:
  match c:
    case ColSpec{name, kind, constraints}:
      Ddl.ColDef{name, col_kind_to_ddl_type(kind), constraints}

def col_specs_to_ddl(cs: List<&2, ColSpec>) -> List<&2, Ddl.ColDef>:
  match cs:
    case Nil{}: Nil{}
    case Con{c, rest}: Con{col_spec_to_ddl(c), col_specs_to_ddl(rest)}

def table_to_create_ddl(if_not_exists: Bool, ts: TableSpec) -> Ddl.DdlStmt:
  match ts:
    case TableSpec{name, cols, constraints, _, strict}:
      Ddl.CreateTable{if_not_exists, name, col_specs_to_ddl(cols), constraints, strict}

def index_to_create_ddl(if_not_exists: Bool, table_name: String, ix: IndexSpec) -> Ddl.DdlStmt:
  match ix:
    case IndexSpec{name, unique, keys, where_pred}:
      Ddl.CreateIndex{unique, if_not_exists, name, table_name, keys, where_pred}

def trigger_to_create_ddl(if_not_exists: Bool, table_name: String, tr: TriggerSpec) -> Ddl.DdlStmt:
  match tr:
    case TriggerSpec{name, timing, event, when_pred, body}:
      Ddl.CreateTrigger{if_not_exists, name, timing, event, table_name, when_pred, body}

def triggers_to_create_ddls(
  +if_not_exists: Bool,
  +table_name: String,
  trs: List<&2, TriggerSpec>
) -> List<&2, Ddl.DdlStmt>:
  match trs:
    case Nil{}: Nil{}
    case Con{tr, rest}:
      Con{trigger_to_create_ddl(if_not_exists, table_name, tr), triggers_to_create_ddls(if_not_exists, table_name, rest)}

def indexes_to_create_ddls(
  +if_not_exists: Bool,
  +table_name: String,
  ixs: List<&2, IndexSpec>
) -> List<&2, Ddl.DdlStmt>:
  match ixs:
    case Nil{}: Nil{}
    case Con{ix, rest}:
      Con{index_to_create_ddl(if_not_exists, table_name, ix), indexes_to_create_ddls(if_not_exists, table_name, rest)}

def table_to_index_ddls(+if_not_exists: Bool, ts: TableSpec) -> List<&2, Ddl.DdlStmt>:
  match ts:
    case TableSpec{name, _, _, ixs, _}:
      indexes_to_create_ddls(if_not_exists, name, ixs)

def table_to_ddls(+if_not_exists: Bool, ts: TableSpec) -> List<&2, Ddl.DdlStmt>:
  match ts:
    case TableSpec{+name, cols, constraints, ixs, strict}:
      Con{
        Ddl.CreateTable{if_not_exists, name, col_specs_to_ddl(cols), constraints, strict},
        indexes_to_create_ddls(if_not_exists, name, ixs)
      }

def table_to_ddls_with_triggers(+if_not_exists: Bool, +ts: TableSpec, trs: List<&2, TriggerSpec>) -> List<&2, Ddl.DdlStmt>:
  List.append(&2, Ddl.DdlStmt, table_to_ddls(if_not_exists, ts), triggers_to_create_ddls(if_not_exists, table_spec_name(ts), trs))

def tables_to_ddls(+if_not_exists: Bool, ts: List<&2, TableSpec>) -> List<&2, Ddl.DdlStmt>:
  match ts:
    case Nil{}: Nil{}
    case Con{t, rest}:
      List.append(&2, Ddl.DdlStmt, table_to_ddls(if_not_exists, t), tables_to_ddls(if_not_exists, rest))

def schema_to_ddls(+if_not_exists: Bool, s: SchemaSpec) -> List<&2, Ddl.DdlStmt>:
  tables_to_ddls(if_not_exists, schema_spec_tables(s))

def schema_to_migration(
  version: String,
  name: String,
  +if_not_exists: Bool,
  s: SchemaSpec
) -> Mig.Migration:
  Mig.Migration{version, name, Mig.ddl_list_to_steps(schema_to_ddls(if_not_exists, s))}

def par_compile_schema(+if_not_exists: Bool, s: SchemaSpec) -> List<&2, Ast.SqlStmt>:
  Ddl.par_compile_ddl_all(schema_to_ddls(if_not_exists, s))

def render_schema_sql(+if_not_exists: Bool, s: SchemaSpec) -> String:
  Mig.par_render_stmts_sql(par_compile_schema(if_not_exists, s))

# Derivation 2: Typed Query Handles (S.Table, S.TextCol, S.NatCol, ...)
# ---------------------------------------------------------------------

def has_col_pk(cs: List<&2, Ddl.ColConstraint>) -> Bool:
  match cs:
    case Nil{}: False{}
    case Con{c, rest}:
      match c:
        case Ddl.CPrimaryKey{}: True{}
        case Ddl.CPrimaryKeyAutoincrement{}: True{}
        case _: has_col_pk(rest)

def cons_if(flag: Bool, name: String, tail: List<&2, String>) -> List<&2, String>:
  match flag:
    case True{}: Con{name, tail}
    case False{}: tail

def collect_col_pks(cs: List<&2, ColSpec>) -> List<&2, String>:
  match cs:
    case Nil{}: Nil{}
    case Con{c, rest}:
      match c:
        case ColSpec{name, _, constraints}:
          cons_if(has_col_pk(constraints), name, collect_col_pks(rest))

def find_table_pk(tcs: List<&2, Ddl.TableConstraint>) -> Maybe<&2, List<&2, String>>:
  match tcs:
    case Nil{}: None{}
    case Con{tc, rest}:
      match tc:
        case Ddl.TcPrimaryKey{cols}: Some{cols}
        case _: find_table_pk(rest)

def pick_pk_cols(found: Maybe<&2, List<&2, String>>, cols: List<&2, ColSpec>) -> List<&2, String>:
  match found:
    case Some{pk_cols}: pk_cols
    case None{}: collect_col_pks(cols)

def table_pk_cols(ts: TableSpec) -> List<&2, String>:
  match ts:
    case TableSpec{_, cols, constraints, _, _}:
      pick_pk_cols(find_table_pk(constraints), cols)

def table_handle(ts: TableSpec) -> S.Table:
  match ts:
    case TableSpec{name, cols, constraints, _, _}:
      S.Table{name, pick_pk_cols(find_table_pk(constraints), cols)}

def text_handle(ts: TableSpec, c: ColSpec) -> S.TextCol:
  S.TextCol{table_spec_name(ts), col_spec_name(c)}

def nat_handle(ts: TableSpec, c: ColSpec) -> S.NatCol:
  S.NatCol{table_spec_name(ts), col_spec_name(c)}

def u32_handle(ts: TableSpec, c: ColSpec) -> S.U32Col:
  S.U32Col{table_spec_name(ts), col_spec_name(c)}

def bool_handle(ts: TableSpec, c: ColSpec) -> S.BoolCol:
  S.BoolCol{table_spec_name(ts), col_spec_name(c)}

def int_handle(ts: TableSpec, c: ColSpec) -> S.IntCol:
  S.IntCol{table_spec_name(ts), col_spec_name(c)}

def null_text_handle(ts: TableSpec, c: ColSpec) -> S.NullTextCol:
  S.NullTextCol{table_spec_name(ts), col_spec_name(c)}

def null_nat_handle(ts: TableSpec, c: ColSpec) -> S.NullNatCol:
  S.NullNatCol{table_spec_name(ts), col_spec_name(c)}

def null_int_handle(ts: TableSpec, c: ColSpec) -> S.NullIntCol:
  S.NullIntCol{table_spec_name(ts), col_spec_name(c)}

def null_u32_handle(ts: TableSpec, c: ColSpec) -> S.NullU32Col:
  S.NullU32Col{table_spec_name(ts), col_spec_name(c)}

def null_bool_handle(ts: TableSpec, c: ColSpec) -> S.NullBoolCol:
  S.NullBoolCol{table_spec_name(ts), col_spec_name(c)}

def pick_maybe_col(eq: Bool, c: ColSpec, fallback: Maybe<&2, ColSpec>) -> Maybe<&2, ColSpec>:
  match eq:
    case True{}: Some{c}
    case False{}: fallback

def find_col(cs: List<&2, ColSpec>, +name: String) -> Maybe<&2, ColSpec>:
  match cs:
    case Nil{}: None{}
    case Con{c, rest}:
      match c:
        case ColSpec{+cn, kind, constraints}:
          pick_maybe_col(String.eq(cn, name), ColSpec{cn, kind, constraints}, find_col(rest, name))

def unwrap_text_handle(tname: String, mc: Maybe<&2, ColSpec>) -> Maybe<&2, S.TextCol>:
  match mc:
    case None{}: None{}
    case Some{c}:
      match c:
        case ColSpec{cn, KText{}, _}: Some{S.TextCol{tname, cn}}
        case ColSpec{_, _, _}: None{}

def unwrap_nat_handle(tname: String, mc: Maybe<&2, ColSpec>) -> Maybe<&2, S.NatCol>:
  match mc:
    case None{}: None{}
    case Some{c}:
      match c:
        case ColSpec{cn, KNat{}, _}: Some{S.NatCol{tname, cn}}
        case ColSpec{_, _, _}: None{}

def unwrap_u32_handle(tname: String, mc: Maybe<&2, ColSpec>) -> Maybe<&2, S.U32Col>:
  match mc:
    case None{}: None{}
    case Some{c}:
      match c:
        case ColSpec{cn, KU32{}, _}: Some{S.U32Col{tname, cn}}
        case ColSpec{_, _, _}: None{}

def unwrap_bool_handle(tname: String, mc: Maybe<&2, ColSpec>) -> Maybe<&2, S.BoolCol>:
  match mc:
    case None{}: None{}
    case Some{c}:
      match c:
        case ColSpec{cn, KBool{}, _}: Some{S.BoolCol{tname, cn}}
        case ColSpec{_, _, _}: None{}

def find_text_handle(ts: TableSpec, +col_name: String) -> Maybe<&2, S.TextCol>:
  match ts:
    case TableSpec{tname, cols, _, _, _}:
      unwrap_text_handle(tname, find_col(cols, col_name))

def find_nat_handle(ts: TableSpec, +col_name: String) -> Maybe<&2, S.NatCol>:
  match ts:
    case TableSpec{tname, cols, _, _, _}:
      unwrap_nat_handle(tname, find_col(cols, col_name))

def find_u32_handle(ts: TableSpec, +col_name: String) -> Maybe<&2, S.U32Col>:
  match ts:
    case TableSpec{tname, cols, _, _, _}:
      unwrap_u32_handle(tname, find_col(cols, col_name))

def find_bool_handle(ts: TableSpec, +col_name: String) -> Maybe<&2, S.BoolCol>:
  match ts:
    case TableSpec{tname, cols, _, _, _}:
      unwrap_bool_handle(tname, find_col(cols, col_name))
