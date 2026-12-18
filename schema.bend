import Base
import ./compiler/ast.bend as Ast
import ./compiler/ddl.bend as DdlT
import ./compiler/migrate.bend as MigT
import ./compiler/schema.bend as S
import ./compiler/spec.bend as Spec
import ./orm.bend as Orm

# Public typed Table & Column schema helpers (Drizzle / Kysely style).
# Define a table and its typed columns once, then reuse them across queries
# and Decode row readers without repeating raw table/column strings.

def table(name: String, pk: List<&2, String>) -> S.Table:
  S.table(name, pk)

def table_from_spec(ts: Spec.TableSpec) -> S.Table:
  Spec.table_handle(ts)

def text_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.TextCol:
  Spec.text_handle(ts, c)

def nat_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.NatCol:
  Spec.nat_handle(ts, c)

def u32_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.U32Col:
  Spec.u32_handle(ts, c)

def bool_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.BoolCol:
  Spec.bool_handle(ts, c)

def text_col(t: S.Table, name: String) -> S.TextCol:
  S.text_col(t, name)

def nat_col(t: S.Table, name: String) -> S.NatCol:
  S.nat_col(t, name)

def u32_col(t: S.Table, name: String) -> S.U32Col:
  S.u32_col(t, name)

def bool_col(t: S.Table, name: String) -> S.BoolCol:
  S.bool_col(t, name)

def t_col(c: S.TextCol) -> Ast.Expr: S.t_col(c)
def n_col(c: S.NatCol) -> Ast.Expr: S.n_col(c)
def u_col(c: S.U32Col) -> Ast.Expr: S.u_col(c)
def b_col(c: S.BoolCol) -> Ast.Expr: S.b_col(c)

def t_qual(c: S.TextCol) -> Ast.Expr: S.t_qual(c)
def n_qual(c: S.NatCol) -> Ast.Expr: S.n_qual(c)
def u_qual(c: S.U32Col) -> Ast.Expr: S.u_qual(c)
def b_qual(c: S.BoolCol) -> Ast.Expr: S.b_qual(c)

def t_excluded(c: S.TextCol) -> Ast.Expr: S.t_excluded(c)
def n_excluded(c: S.NatCol) -> Ast.Expr: S.n_excluded(c)
def u_excluded(c: S.U32Col) -> Ast.Expr: S.u_excluded(c)
def b_excluded(c: S.BoolCol) -> Ast.Expr: S.b_excluded(c)

def t_eq(c: S.TextCol, v: String) -> Ast.Expr: S.t_eq(c, v)
def t_ne(c: S.TextCol, v: String) -> Ast.Expr: S.t_ne(c, v)
def t_is_null(c: S.TextCol) -> Ast.Expr: S.t_is_null(c)
def t_is_not_null(c: S.TextCol) -> Ast.Expr: S.t_is_not_null(c)

def n_eq(c: S.NatCol, v: Nat) -> Ast.Expr: S.n_eq(c, v)
def n_ne(c: S.NatCol, v: Nat) -> Ast.Expr: S.n_ne(c, v)
def n_lt(c: S.NatCol, v: Nat) -> Ast.Expr: S.n_lt(c, v)
def n_le(c: S.NatCol, v: Nat) -> Ast.Expr: S.n_le(c, v)
def n_gt(c: S.NatCol, v: Nat) -> Ast.Expr: S.n_gt(c, v)
def n_ge(c: S.NatCol, v: Nat) -> Ast.Expr: S.n_ge(c, v)
def n_is_null(c: S.NatCol) -> Ast.Expr: S.n_is_null(c)
def n_is_not_null(c: S.NatCol) -> Ast.Expr: S.n_is_not_null(c)

def u_eq(c: S.U32Col, v: U32) -> Ast.Expr: S.u_eq(c, v)
def u_le(c: S.U32Col, v: U32) -> Ast.Expr: S.u_le(c, v)
def u_ge(c: S.U32Col, v: U32) -> Ast.Expr: S.u_ge(c, v)

def b_eq(c: S.BoolCol, v: Bool) -> Ast.Expr: S.b_eq(c, v)
def t_eq_col(a: S.TextCol, b: S.TextCol) -> Ast.Expr: S.t_eq_col(a, b)
def n_eq_col(a: S.NatCol, b: S.NatCol) -> Ast.Expr: S.n_eq_col(a, b)
def t_in(c: S.TextCol, xs: List<&2, String>) -> Ast.Expr: Orm.in_texts(S.t_col(c), xs)
def t_not_in(c: S.TextCol, xs: List<&2, String>) -> Ast.Expr: Orm.not_in_texts(S.t_col(c), xs)
def n_in(c: S.NatCol, xs: List<&2, Nat>) -> Ast.Expr: Orm.in_nats(S.n_col(c), xs)
def t_sel_qual(c: S.TextCol) -> Ast.SelectItem: S.t_sel_qual(c)
def n_sel_qual(c: S.NatCol) -> Ast.SelectItem: S.n_sel_qual(c)
def u_sel_qual(c: S.U32Col) -> Ast.SelectItem: S.u_sel_qual(c)

def t_field(c: S.TextCol, v: String) -> Ast.Field: S.t_field(c, v)
def t_field_maybe(c: S.TextCol, m: Maybe<&2, String>) -> Ast.Field: S.t_field_maybe(c, m)
def t_field_expr(c: S.TextCol, e: Ast.Expr) -> Ast.Field: S.t_field_expr(c, e)

def n_field(c: S.NatCol, v: Nat) -> Ast.Field: S.n_field(c, v)
def n_field_maybe(c: S.NatCol, m: Maybe<&2, Nat>) -> Ast.Field: S.n_field_maybe(c, m)
def n_field_expr(c: S.NatCol, e: Ast.Expr) -> Ast.Field: S.n_field_expr(c, e)

def u_field(c: S.U32Col, v: U32) -> Ast.Field: S.u_field(c, v)
def u_field_maybe(c: S.U32Col, m: Maybe<&2, U32>) -> Ast.Field: S.u_field_maybe(c, m)

def b_field(c: S.BoolCol, v: Bool) -> Ast.Field: S.b_field(c, v)
def b_field_maybe(c: S.BoolCol, m: Maybe<&2, Bool>) -> Ast.Field: S.b_field_maybe(c, m)

def t_set(c: S.TextCol, v: String) -> Ast.Assign: S.t_set(c, v)
def t_set_maybe(c: S.TextCol, m: Maybe<&2, String>) -> Ast.Assign: S.t_set_maybe(c, m)
def t_set_expr(c: S.TextCol, e: Ast.Expr) -> Ast.Assign: S.t_set_expr(c, e)
def t_set_excluded(c: S.TextCol) -> Ast.Assign: S.t_set_excluded(c)

def n_set(c: S.NatCol, v: Nat) -> Ast.Assign: S.n_set(c, v)
def n_set_maybe(c: S.NatCol, m: Maybe<&2, Nat>) -> Ast.Assign: S.n_set_maybe(c, m)
def n_set_expr(c: S.NatCol, e: Ast.Expr) -> Ast.Assign: S.n_set_expr(c, e)
def n_set_excluded(c: S.NatCol) -> Ast.Assign: S.n_set_excluded(c)

def u_set(c: S.U32Col, v: U32) -> Ast.Assign: S.u_set(c, v)
def u_set_maybe(c: S.U32Col, m: Maybe<&2, U32>) -> Ast.Assign: S.u_set_maybe(c, m)
def u_set_excluded(c: S.U32Col) -> Ast.Assign: S.u_set_excluded(c)

def b_set(c: S.BoolCol, v: Bool) -> Ast.Assign: S.b_set(c, v)
def b_set_maybe(c: S.BoolCol, m: Maybe<&2, Bool>) -> Ast.Assign: S.b_set_maybe(c, m)

def t_sel(c: S.TextCol) -> Ast.SelectItem: S.t_sel(c)
def t_sel_as(c: S.TextCol, alias: String) -> Ast.SelectItem: S.t_sel_as(c, alias)
def n_sel(c: S.NatCol) -> Ast.SelectItem: S.n_sel(c)
def n_sel_as(c: S.NatCol, alias: String) -> Ast.SelectItem: S.n_sel_as(c, alias)
def u_sel(c: S.U32Col) -> Ast.SelectItem: S.u_sel(c)
def u_sel_as(c: S.U32Col, alias: String) -> Ast.SelectItem: S.u_sel_as(c, alias)
def b_sel(c: S.BoolCol) -> Ast.SelectItem: S.b_sel(c)

def t_asc(c: S.TextCol) -> Ast.OrderBy: S.t_asc(c)
def t_desc(c: S.TextCol) -> Ast.OrderBy: S.t_desc(c)
def n_asc(c: S.NatCol) -> Ast.OrderBy: S.n_asc(c)
def n_desc(c: S.NatCol) -> Ast.OrderBy: S.n_desc(c)
def u_asc(c: S.U32Col) -> Ast.OrderBy: S.u_asc(c)
def u_desc(c: S.U32Col) -> Ast.OrderBy: S.u_desc(c)

# Table-level query entrypoints
# -----------------------------

def select_from(t: S.Table, items: List<&2, Ast.SelectItem>) -> Ast.Query:
  Orm.select_items(S.table_name(t), items)

def insert_into(t: S.Table, +fs: List<&2, Ast.Field>) -> Ast.Query:
  Orm.insert(S.table_name(t), fs)

def insert_ignore_pk(+t: S.Table, +fs: List<&2, Ast.Field>) -> Ast.Query:
  Orm.on_conflict_do_nothing(Orm.insert(S.table_name(t), fs), S.table_pk(t))

def upsert_pk(+t: S.Table, +fs: List<&2, Ast.Field>, sets: List<&2, Ast.Assign>) -> Ast.Query:
  Orm.on_conflict_do_update(Orm.insert(S.table_name(t), fs), S.table_pk(t), sets)

def update_table(t: S.Table, sets: List<&2, Ast.Assign>) -> Ast.Query:
  Orm.update(S.table_name(t), sets)

def delete_from(t: S.Table) -> Ast.Query:
  Orm.delete(S.table_name(t))

def inner_join_table(q: Ast.Query, t: S.Table, on: Ast.Expr) -> Ast.Query:
  Orm.inner_join(q, S.table_name(t), on)

def left_join_table(q: Ast.Query, t: S.Table, on: Ast.Expr) -> Ast.Query:
  Orm.left_join(q, S.table_name(t), on)

# Single-source-of-truth SchemaSpec -> DDL + Typed Query Handles
# --------------------------------------------------------------

def text_col_spec(name: String, constraints: List<&2, DdlT.ColConstraint>) -> Spec.ColSpec:
  Spec.text_col(name, constraints)

def nat_col_spec(name: String, constraints: List<&2, DdlT.ColConstraint>) -> Spec.ColSpec:
  Spec.nat_col(name, constraints)

def u32_col_spec(name: String, constraints: List<&2, DdlT.ColConstraint>) -> Spec.ColSpec:
  Spec.u32_col(name, constraints)

def bool_col_spec(name: String, constraints: List<&2, DdlT.ColConstraint>) -> Spec.ColSpec:
  Spec.bool_col(name, constraints)

def int_col_spec(name: String, constraints: List<&2, DdlT.ColConstraint>) -> Spec.ColSpec:
  Spec.int_col(name, constraints)

def real_col_spec(name: String, constraints: List<&2, DdlT.ColConstraint>) -> Spec.ColSpec:
  Spec.real_col(name, constraints)

def blob_col_spec(name: String, constraints: List<&2, DdlT.ColConstraint>) -> Spec.ColSpec:
  Spec.blob_col(name, constraints)

def index_spec(name: String, cols: List<&2, String>) -> Spec.IndexSpec:
  Spec.index(name, cols)

def unique_index_spec(name: String, cols: List<&2, String>) -> Spec.IndexSpec:
  Spec.unique_index(name, cols)

def partial_index_spec(name: String, cols: List<&2, String>, where_pred: Ast.Expr) -> Spec.IndexSpec:
  Spec.partial_index(name, cols, where_pred)

def partial_unique_index_spec(name: String, cols: List<&2, String>, where_pred: Ast.Expr) -> Spec.IndexSpec:
  Spec.partial_unique_index(name, cols, where_pred)

def key_index_spec(name: String, keys: List<&2, DdlT.IndexKey>) -> Spec.IndexSpec:
  Spec.key_index(name, keys)

def unique_key_index_spec(name: String, keys: List<&2, DdlT.IndexKey>) -> Spec.IndexSpec:
  Spec.unique_key_index(name, keys)

def partial_key_index_spec(name: String, keys: List<&2, DdlT.IndexKey>, where_pred: Ast.Expr) -> Spec.IndexSpec:
  Spec.partial_key_index(name, keys, where_pred)

def partial_unique_key_index_spec(name: String, keys: List<&2, DdlT.IndexKey>, where_pred: Ast.Expr) -> Spec.IndexSpec:
  Spec.partial_unique_key_index(name, keys, where_pred)

def trigger_spec(name: String, timing: DdlT.TriggerTiming, event: DdlT.TriggerEvent, when_pred: Maybe<&2, Ast.Expr>, body: List<&2, DdlT.TriggerStmt>) -> Spec.TriggerSpec:
  Spec.trigger_spec(name, timing, event, when_pred, body)

def table_spec(
  name: String,
  cols: List<&2, Spec.ColSpec>,
  constraints: List<&2, DdlT.TableConstraint>,
  indexes: List<&2, Spec.IndexSpec>
) -> Spec.TableSpec:
  Spec.table_spec(name, cols, constraints, indexes)

def table_spec_non_strict(
  name: String,
  cols: List<&2, Spec.ColSpec>,
  constraints: List<&2, DdlT.TableConstraint>,
  indexes: List<&2, Spec.IndexSpec>
) -> Spec.TableSpec:
  Spec.table_spec_non_strict(name, cols, constraints, indexes)

def schema_spec(tables: List<&2, Spec.TableSpec>) -> Spec.SchemaSpec:
  Spec.schema_spec(tables)

def col_spec_to_ddl(c: Spec.ColSpec) -> DdlT.ColDef:
  Spec.col_spec_to_ddl(c)

def table_spec_to_create_ddl(if_not_exists: Bool, ts: Spec.TableSpec) -> DdlT.DdlStmt:
  Spec.table_to_create_ddl(if_not_exists, ts)

def table_spec_to_index_ddls(+if_not_exists: Bool, ts: Spec.TableSpec) -> List<&2, DdlT.DdlStmt>:
  Spec.table_to_index_ddls(if_not_exists, ts)

def table_spec_to_ddls(+if_not_exists: Bool, ts: Spec.TableSpec) -> List<&2, DdlT.DdlStmt>:
  Spec.table_to_ddls(if_not_exists, ts)

def trigger_spec_to_ddl(if_not_exists: Bool, table_name: String, tr: Spec.TriggerSpec) -> DdlT.DdlStmt:
  Spec.trigger_to_create_ddl(if_not_exists, table_name, tr)

def triggers_to_create_ddls(+if_not_exists: Bool, +table_name: String, trs: List<&2, Spec.TriggerSpec>) -> List<&2, DdlT.DdlStmt>:
  Spec.triggers_to_create_ddls(if_not_exists, table_name, trs)

def table_spec_to_ddls_with_triggers(+if_not_exists: Bool, +ts: Spec.TableSpec, trs: List<&2, Spec.TriggerSpec>) -> List<&2, DdlT.DdlStmt>:
  Spec.table_to_ddls_with_triggers(if_not_exists, ts, trs)

def schema_spec_to_ddls(+if_not_exists: Bool, s: Spec.SchemaSpec) -> List<&2, DdlT.DdlStmt>:
  Spec.schema_to_ddls(if_not_exists, s)

def schema_spec_to_migration(version: String, name: String, +if_not_exists: Bool, s: Spec.SchemaSpec) -> MigT.Migration:
  Spec.schema_to_migration(version, name, if_not_exists, s)

def par_compile_schema_spec(+if_not_exists: Bool, s: Spec.SchemaSpec) -> List<&2, Ast.SqlStmt>:
  Spec.par_compile_schema(if_not_exists, s)

def render_schema_spec_sql(+if_not_exists: Bool, s: Spec.SchemaSpec) -> String:
  Spec.render_schema_sql(if_not_exists, s)

def find_text_col_from_spec(ts: Spec.TableSpec, +col_name: String) -> Maybe<&2, S.TextCol>:
  Spec.find_text_handle(ts, col_name)

def find_nat_col_from_spec(ts: Spec.TableSpec, +col_name: String) -> Maybe<&2, S.NatCol>:
  Spec.find_nat_handle(ts, col_name)

def find_u32_col_from_spec(ts: Spec.TableSpec, +col_name: String) -> Maybe<&2, S.U32Col>:
  Spec.find_u32_handle(ts, col_name)

def find_bool_col_from_spec(ts: Spec.TableSpec, +col_name: String) -> Maybe<&2, S.BoolCol>:
  Spec.find_bool_handle(ts, col_name)

def int_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.IntCol: Spec.int_handle(ts, c)
def null_text_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.NullTextCol: Spec.null_text_handle(ts, c)
def null_nat_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.NullNatCol: Spec.null_nat_handle(ts, c)
def null_int_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.NullIntCol: Spec.null_int_handle(ts, c)
def null_u32_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.NullU32Col: Spec.null_u32_handle(ts, c)
def null_bool_col_from_spec(ts: Spec.TableSpec, c: Spec.ColSpec) -> S.NullBoolCol: Spec.null_bool_handle(ts, c)

def int_col(t: S.Table, name: String) -> S.IntCol: S.int_col(t, name)
def null_text_col(t: S.Table, name: String) -> S.NullTextCol: S.null_text_col(t, name)
def null_nat_col(t: S.Table, name: String) -> S.NullNatCol: S.null_nat_col(t, name)
def null_int_col(t: S.Table, name: String) -> S.NullIntCol: S.null_int_col(t, name)
def i_col(c: S.IntCol) -> Ast.Expr: S.i_col(c)
def i_eq(c: S.IntCol, neg: Bool, mag: Nat) -> Ast.Expr: S.i_eq(c, neg, mag)
def i_lt(c: S.IntCol, neg: Bool, mag: Nat) -> Ast.Expr: S.i_lt(c, neg, mag)
def i_gt(c: S.IntCol, neg: Bool, mag: Nat) -> Ast.Expr: S.i_gt(c, neg, mag)
def i_field(c: S.IntCol, neg: Bool, mag: Nat) -> Ast.Field: S.i_field(c, neg, mag)
def i_set(c: S.IntCol, neg: Bool, mag: Nat) -> Ast.Assign: S.i_set(c, neg, mag)
def i_sel(c: S.IntCol) -> Ast.SelectItem: S.i_sel(c)
def nt_col(c: S.NullTextCol) -> Ast.Expr: S.nt_col(c)
def nt_is_null(c: S.NullTextCol) -> Ast.Expr: S.nt_is_null(c)
def nt_is_not_null(c: S.NullTextCol) -> Ast.Expr: S.nt_is_not_null(c)
def nt_sel(c: S.NullTextCol) -> Ast.SelectItem: S.nt_sel(c)
def nt_field(c: S.NullTextCol, m: Maybe<&2, String>) -> Ast.Field: S.nt_field(c, m)
def nt_set(c: S.NullTextCol, m: Maybe<&2, String>) -> Ast.Assign: S.nt_set(c, m)
def nn_col(c: S.NullNatCol) -> Ast.Expr: S.nn_col(c)
def nn_is_null(c: S.NullNatCol) -> Ast.Expr: S.nn_is_null(c)
def nn_is_not_null(c: S.NullNatCol) -> Ast.Expr: S.nn_is_not_null(c)
def nn_sel(c: S.NullNatCol) -> Ast.SelectItem: S.nn_sel(c)
def nn_field(c: S.NullNatCol, m: Maybe<&2, Nat>) -> Ast.Field: S.nn_field(c, m)
def nn_set(c: S.NullNatCol, m: Maybe<&2, Nat>) -> Ast.Assign: S.nn_set(c, m)
def ni_col(c: S.NullIntCol) -> Ast.Expr: S.ni_col(c)
def ni_is_null(c: S.NullIntCol) -> Ast.Expr: S.ni_is_null(c)
def ni_sel(c: S.NullIntCol) -> Ast.SelectItem: S.ni_sel(c)
def ni_field(c: S.NullIntCol, m: Maybe<&2, S.SignedInt>) -> Ast.Field: S.ni_field(c, m)
