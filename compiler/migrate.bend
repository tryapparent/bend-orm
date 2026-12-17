import Base
import ./ast.bend as Ast
import ./compile.bend as Compile
import ./ddl.bend as Ddl
import ./parallel.bend as Par

# Ordered SQLite / Cloudflare D1 migrations mixing DDL and DML statements.
# Compiles to deterministic Wrangler d1_migrations SQL text and/or parameterized
# SqlStmt lists suitable for D1 batch execution.

type MigrationStep is Data:
  MStepDdl{ddl: Ddl.DdlStmt}
  MStepQuery{query: Ast.Query}

type Migration is Data:
  Migration{
    version: String,
    name: String,
    steps: List<&2, MigrationStep>
  }

def step_ddl(d: Ddl.DdlStmt) -> MigrationStep:
  MStepDdl{d}

def step_query(q: Ast.Query) -> MigrationStep:
  MStepQuery{q}

def migration(version: String, name: String, steps: List<&2, MigrationStep>) -> Migration:
  Migration{version, name, steps}

def migration_version(m: Migration) -> String:
  match m:
    case Migration{version, _, _}: version

def migration_name(m: Migration) -> String:
  match m:
    case Migration{_, name, _}: name

def migration_steps(m: Migration) -> List<&2, MigrationStep>:
  match m:
    case Migration{_, _, steps}: steps

# Standard Wrangler d1_migrations filename: "<version>_<name>.sql".
def filename(m: Migration) -> String:
  match m:
    case Migration{version, name, _}:
      version ++ "_" ++ name ++ ".sql"

def compile_step_st(s: MigrationStep, st: Compile.St) -> Compile.Out:
  match s:
    case MStepDdl{d}: Ddl.compile_ddl_st(d, st)
    case MStepQuery{q}: Compile.compile_query_st(q, st)

def compile_step(s: MigrationStep) -> Ast.SqlStmt:
  Compile.out_to_stmt(compile_step_st(s, Compile.st_init()))

def compile_steps(xs: List<&2, MigrationStep>) -> List<&2, Ast.SqlStmt>:
  match xs:
    case Nil{}: Nil{}
    case Con{s, rest}: Con{compile_step(s), compile_steps(rest)}

def par_compile_steps(xs: List<&2, MigrationStep>) -> List<&2, Ast.SqlStmt>:
  Par.par_batch(
    ~MigrationStep,
    ~List<&2, Ast.SqlStmt>,
    ~ys => compile_steps(ys),
    ~a => b => List.append(&2, Ast.SqlStmt, a, b),
    4n,
    xs
  )

def compile_migration(m: Migration) -> List<&2, Ast.SqlStmt>:
  compile_steps(migration_steps(m))

def par_compile_migration(m: Migration) -> List<&2, Ast.SqlStmt>:
  par_compile_steps(migration_steps(m))

def compile_migrations(ms: List<&2, Migration>) -> List<&2, Ast.SqlStmt>:
  match ms:
    case Nil{}: Nil{}
    case Con{m, rest}:
      List.append(&2, Ast.SqlStmt, compile_migration(m), compile_migrations(rest))

def par_compile_migrations(ms: List<&2, Migration>) -> List<&2, Ast.SqlStmt>:
  Par.par_batch(
    ~Migration,
    ~List<&2, Ast.SqlStmt>,
    ~xs => compile_migrations(xs),
    ~a => b => List.append(&2, Ast.SqlStmt, a, b),
    2n,
    ms
  )

# Deterministic SQL rendering for Wrangler d1_migrations .sql files.
def render_stmts_sql(stmts: List<&2, Ast.SqlStmt>) -> String:
  match stmts:
    case Nil{}: ""
    case Con{s, rest}:
      Compile.stmt_sql(s) ++ ";\n" ++ render_stmts_sql(rest)

def par_render_stmts_sql(stmts: List<&2, Ast.SqlStmt>) -> String:
  Par.par_batch(
    ~Ast.SqlStmt,
    ~String,
    ~xs => render_stmts_sql(xs),
    ~a => b => a ++ b,
    4n,
    stmts
  )

def render_migration_sql(m: Migration) -> String:
  match m:
    case Migration{version, name, steps}:
      "-- Migration: " ++ version ++ "_" ++ name ++ "\n"
        ++ par_render_stmts_sql(par_compile_steps(steps))

def render_migrations_sql_seq(ms: List<&2, Migration>) -> String:
  match ms:
    case Nil{}: ""
    case Con{m, rest}:
      render_migration_sql(m) ++ render_migrations_sql_seq(rest)

def render_migrations_sql(ms: List<&2, Migration>) -> String:
  Par.par_batch(
    ~Migration,
    ~String,
    ~xs => render_migrations_sql_seq(xs),
    ~a => b => a ++ b,
    2n,
    ms
  )

# Standard SQLite table-rebuild sequence (used when widening CHECK constraints
# or altering column constraints):
#   1. ALTER TABLE <table_name> RENAME TO <temp_name>
#   2. <new_table_ddl>
#   3. INSERT INTO <table_name> (<copy_cols>) SELECT <copy_cols> FROM <temp_name>
#   4. DROP TABLE <temp_name>
#   5. Any post-rebuild indexes
def sel_copy_cols(cols: List<&2, String>) -> List<&2, Ast.SelectItem>:
  match cols:
    case Nil{}: Nil{}
    case Con{c, rest}: Con{Ast.SelItem{Ast.ECol{c}, None{}}, sel_copy_cols(rest)}

def ddl_list_to_steps(ds: List<&2, Ddl.DdlStmt>) -> List<&2, MigrationStep>:
  match ds:
    case Nil{}: Nil{}
    case Con{d, rest}: Con{MStepDdl{d}, ddl_list_to_steps(rest)}

def rebuild_table_steps(
  +table_name: String,
  +temp_name: String,
  new_table_ddl: Ddl.DdlStmt,
  +copy_cols: List<&2, String>,
  post_indexes: List<&2, Ddl.DdlStmt>
) -> List<&2, MigrationStep>:
  copy_select : Ast.SelectQuery = Ast.SelectQuery{
    False{},
    Some{temp_name},
    Nil{},
    sel_copy_cols(copy_cols),
    None{},
    Nil{},
    None{},
    None{}
  }
  copy_insert : Ast.Query = Ast.QInsert{
    table_name,
    copy_cols,
    Ast.InsSelect{copy_select},
    Ast.NoConflict{},
    Nil{}
  }
  base_steps : List<&2, MigrationStep> = [
    MStepDdl{Ddl.AlterRenameTable{table_name, temp_name}},
    MStepDdl{new_table_ddl},
    MStepQuery{copy_insert},
    MStepDdl{Ddl.DropTable{False{}, temp_name}}
  ]
  List.append(&2, MigrationStep, base_steps, ddl_list_to_steps(post_indexes))

def rebuild_table_mapped_steps(
  +old_table_name: String,
  +new_table_name: String,
  +temp_name: String,
  new_table_ddl: Ddl.DdlStmt,
  +dest_cols: List<&2, String>,
  +src_cols: List<&2, String>,
  post_indexes: List<&2, Ddl.DdlStmt>
) -> List<&2, MigrationStep>:
  match dest_cols:
    case Nil{}:
      base_steps : List<&2, MigrationStep> = [
        MStepDdl{Ddl.AlterRenameTable{old_table_name, temp_name}},
        MStepDdl{new_table_ddl},
        MStepDdl{Ddl.DropTable{False{}, temp_name}}
      ]
      List.append(&2, MigrationStep, base_steps, ddl_list_to_steps(post_indexes))
    case Con{dc, drest}:
      copy_select : Ast.SelectQuery = Ast.SelectQuery{
        False{},
        Some{temp_name},
        Nil{},
        sel_copy_cols(src_cols),
        None{},
        Nil{},
        None{},
        None{}
      }
      copy_insert : Ast.Query = Ast.QInsert{
        new_table_name,
        Con{dc, drest},
        Ast.InsSelect{copy_select},
        Ast.NoConflict{},
        Nil{}
      }
      base_steps : List<&2, MigrationStep> = [
        MStepDdl{Ddl.AlterRenameTable{old_table_name, temp_name}},
        MStepDdl{new_table_ddl},
        MStepQuery{copy_insert},
        MStepDdl{Ddl.DropTable{False{}, temp_name}}
      ]
      List.append(&2, MigrationStep, base_steps, ddl_list_to_steps(post_indexes))

# Cloudflare D1 / Wrangler-compatible migration ledger helpers.
def d1_migrations_table() -> Ddl.DdlStmt:
  Ddl.CreateTable{
    True{},
    "d1_migrations",
    [
      Ddl.ColDef{"name", Ddl.TText{}, [Ddl.CPrimaryKey{}, Ddl.CNotNull{}]},
      Ddl.ColDef{"applied_at", Ddl.TText{}, [Ddl.CNotNull{}]}
    ],
    Nil{},
    True{}
  }

def record_migration_query(m: Migration, applied_at: String) -> Ast.Query:
  Ast.QInsert{
    "d1_migrations",
    ["name", "applied_at"],
    Ast.InsValues{[Ast.EParam{Ast.VText{filename(m)}}, Ast.EParam{Ast.VText{applied_at}}]},
    Ast.DoNothing{["name"]},
    Nil{}
  }

def list_applied_migrations_query() -> Ast.Query:
  Ast.QSelect{
    Ast.SelectQuery{
      False{},
      Some{"d1_migrations"},
      Nil{},
      [Ast.SelItem{Ast.ECol{"name"}, None{}}, Ast.SelItem{Ast.ECol{"applied_at"}, None{}}],
      None{},
      [Ast.OrderBy{"name", Ast.Asc{}}],
      None{},
      None{}
    }
  }

# Deterministic 32-bit hex checksum (djb2) for migration drift detection.
def hash32_go(s: String, h: U32) -> U32:
  match s:
    case SNil{}: h
    case SCon{ch, rest}:
      hash32_go(rest, (((h * 33 : U32) + Char.to_u32(ch) : U32) : U32))

def hex_pick(lt: Bool, n: U32) -> Char:
  match lt:
    case True{}: Char.from_u32((48 + n : U32))
    case False{}: Char.from_u32((87 + n : U32))

def hex_nibble(+n: U32) -> Char:
  hex_pick(((n < 10 : U32) : Bool), n)

def u32_hex_go(rem: Nat, +x: U32, acc: String) -> String:
  match rem:
    case 0n: acc
    case 1n+p:
      u32_hex_go(p, (x / 16 : U32), SCon{hex_nibble((x % 16 : U32)), acc})

def u32_hex8(x: U32) -> String:
  u32_hex_go(8n, x, "")

def migration_checksum(m: Migration) -> String:
  u32_hex8(hash32_go(render_migration_sql(m), (5381 : U32)))

def d1_migrations_ledger_table() -> Ddl.DdlStmt:
  Ddl.CreateTable{
    True{},
    "d1_migrations",
    [
      Ddl.ColDef{"name", Ddl.TText{}, [Ddl.CPrimaryKey{}, Ddl.CNotNull{}]},
      Ddl.ColDef{"checksum", Ddl.TText{}, [Ddl.CNotNull{}]},
      Ddl.ColDef{"applied_at", Ddl.TText{}, [Ddl.CNotNull{}]}
    ],
    Nil{},
    True{}
  }

def record_migration_checksum_query(+m: Migration, applied_at: String) -> Ast.Query:
  Ast.QInsert{
    "d1_migrations",
    ["name", "checksum", "applied_at"],
    Ast.InsValues{[
      Ast.EParam{Ast.VText{filename(m)}},
      Ast.EParam{Ast.VText{migration_checksum(m)}},
      Ast.EParam{Ast.VText{applied_at}}
    ]},
    Ast.DoNothing{["name"]},
    Nil{}
  }

def list_applied_checksums_query() -> Ast.Query:
  Ast.QSelect{
    Ast.SelectQuery{
      False{},
      Some{"d1_migrations"},
      Nil{},
      [
        Ast.SelItem{Ast.ECol{"name"}, None{}},
        Ast.SelItem{Ast.ECol{"checksum"}, None{}},
        Ast.SelItem{Ast.ECol{"applied_at"}, None{}}
      ],
      None{},
      [Ast.OrderBy{"name", Ast.Asc{}}],
      None{},
      None{}
    }
  }
