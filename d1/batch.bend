import Base
import bend-kit-bytes@0.3.3.3/bytes.bend as Bytes
import bend-kit-json@0.7.3.2/json.bend as Json
import ../compiler/ast.bend as Ast
import ../compiler/compile.bend as Compile
import ../compiler/ddl.bend as Ddl
import ../compiler/diff.bend as Diff
import ../compiler/emit.bend as Emit
import ../compiler/migrate.bend as Mig
import ../compiler/parallel.bend as Par

def val_to_json(val: Ast.Val) -> Json.Val:
  match val:
    case Ast.VNull{}: Json.Null{}
    case Ast.VText{s}: Json.Str{Json.utf8(s)}
    case Ast.VNat{n}: Json.Num{Json.utf8(Nat.show(n))}
    case Ast.VInt{neg, mag}: Json.Num{Json.utf8(Compile.render_signed_nat(neg, mag))}
    case Ast.VU32{u}: Json.Num{Json.utf8(U32.show(u))}
    case Ast.VBool{b}: Json.Flag{b}

def params_to_json(params: List<&2, Ast.Val>) -> List<&1, Json.Val>:
  match params:
    case Nil{}: Nil{}
    case Con{v, rest}: Con{val_to_json(v), params_to_json(rest)}

def stmt_to_json(stmt: Ast.SqlStmt) -> Json.Val:
  match stmt:
    case Ast.SqlStmt{sql, params}:
      Json.Obj{
        Con{(Json.utf8("sql"), Json.Str{Json.utf8(sql)}),
          Con{(Json.utf8("params"), Json.Arr{params_to_json(params)}), Nil{}}}
      }

def stmts_to_json(stmts: List<&2, Ast.SqlStmt>) -> List<&1, Json.Val>:
  match stmts:
    case Nil{}: Nil{}
    case Con{s, rest}: Con{stmt_to_json(s), stmts_to_json(rest)}

def batch_val(stmts: List<&2, Ast.SqlStmt>) -> Json.Val:
  Json.Obj{Con{(Json.utf8("statements"), Json.Arr{stmts_to_json(stmts)}), Nil{}}}

# Encode a single compiled statement as {"sql":"...","params":[...]} for
# Cloudflare Worker JS hosts: const { sql, params } = JSON.parse(...);
# db.prepare(sql).bind(...params).
def encode_prepared_stmt(stmt: Ast.SqlStmt) -> String:
  Bytes.to_string(Json.encode.bytes(stmt_to_json(stmt)))

def encode_prepared_query(q: Ast.Query) -> String:
  encode_prepared_stmt(Compile.compile(q))

def encode_prepared_ddl(d: Ddl.DdlStmt) -> String:
  encode_prepared_stmt(Ddl.compile_ddl(d))

def encode_stmt_items(stmts: List<&2, Ast.SqlStmt>) -> String:
  match stmts:
    case Nil{}: ""
    case Con{s, rest}:
      Compile.join_pair(encode_prepared_stmt(s), ",", encode_stmt_items(rest))

def encode_stmts(stmts: List<&2, Ast.SqlStmt>) -> String:
  body : String = Par.par_batch(
    ~Ast.SqlStmt,
    ~String,
    ~xs => encode_stmt_items(xs),
    ~a => b => Compile.join_pair(a, ",", b),
    4n,
    stmts
  )
  "{\"statements\":[" ++ body ++ "]}"

def encode_stmt(stmt: Ast.SqlStmt) -> String:
  encode_stmts([stmt])

# Uses fork-join parallel compilation across multi-statement batches.
def encode_batch(qs: List<&2, Ast.Query>) -> String:
  encode_stmts(Compile.par_compile_all(qs))

def encode_query(q: Ast.Query) -> String:
  encode_stmt(Compile.compile(q))

def encode_ddl_batch(ds: List<&2, Ddl.DdlStmt>) -> String:
  encode_stmts(Ddl.par_compile_ddl_all(ds))

def encode_migration_batch(m: Mig.Migration) -> String:
  encode_stmts(Mig.par_compile_migration(m))

def encode_migrations_batch(ms: List<&2, Mig.Migration>) -> String:
  encode_stmts(Mig.par_compile_migrations(ms))

def migration_to_json_with_sep(sep: String, +m: Mig.Migration) -> Json.Val:
  stmts : List<&2, Ast.SqlStmt> = Mig.par_compile_migration(m)
  Json.Obj{
    Con{(Json.utf8("version"), Json.Str{Json.utf8(Mig.migration_version(m))}),
      Con{(Json.utf8("name"), Json.Str{Json.utf8(Mig.migration_name(m))}),
        Con{(Json.utf8("filename"), Json.Str{Json.utf8(Mig.filename_with_sep(sep, m))}),
          Con{(Json.utf8("sql"), Json.Str{Json.utf8(Mig.render_migration_sql(m))}),
            Con{(Json.utf8("statements"), Json.Arr{stmts_to_json(stmts)}), Nil{}}}}}}
  }

def migration_to_json(+m: Mig.Migration) -> Json.Val:
  migration_to_json_with_sep("_", m)

def encode_one_migration_manifest_with_sep(sep: String, +m: Mig.Migration) -> String:
  Bytes.to_string(Json.encode.bytes(migration_to_json_with_sep(sep, m)))

def encode_one_migration_manifest(+m: Mig.Migration) -> String:
  encode_one_migration_manifest_with_sep("_", m)

def encode_manifest_items_with_sep(+sep: String, ms: List<&2, Mig.Migration>) -> String:
  match ms:
    case Nil{}: ""
    case Con{m, rest}:
      Compile.join_pair(encode_one_migration_manifest_with_sep(sep, m), ",", encode_manifest_items_with_sep(sep, rest))

def encode_manifest_items(ms: List<&2, Mig.Migration>) -> String:
  encode_manifest_items_with_sep("_", ms)

def encode_migration_manifest_with_sep(sep: String, ms: List<&2, Mig.Migration>) -> String:
  body : String = Par.par_batch_ctx(
    ~String,
    ~Mig.Migration,
    ~String,
    ~s => xs => encode_manifest_items_with_sep(s, xs),
    ~a => b => Compile.join_pair(a, ",", b),
    2n,
    sep,
    ms
  )
  "[" ++ body ++ "]"

def encode_migration_manifest(ms: List<&2, Mig.Migration>) -> String:
  encode_migration_manifest_with_sep("_", ms)

# Structured JSON diff plan for CLI tools & AI coding agents:
# includes version, name, filename, checksum, safe flag, destructive list,
# reviewable SQL preview, typed Bend2 source code, and compiled statements.
def destructive_to_json(d: Diff.DestructiveChange) -> Json.Val:
  match d:
    case Diff.DropTableChange{t}:
      Json.Obj{
        Con{(Json.utf8("kind"), Json.Str{Json.utf8("drop_table")}),
          Con{(Json.utf8("table"), Json.Str{Json.utf8(t)}), Nil{}}}
      }
    case Diff.DropColumnChange{t, c}:
      Json.Obj{
        Con{(Json.utf8("kind"), Json.Str{Json.utf8("drop_column")}),
          Con{(Json.utf8("table"), Json.Str{Json.utf8(t)}),
            Con{(Json.utf8("column"), Json.Str{Json.utf8(c)}), Nil{}}}}
      }

def destructives_to_json(ds: List<&2, Diff.DestructiveChange>) -> List<&1, Json.Val>:
  match ds:
    case Nil{}: Nil{}
    case Con{d, rest}: Con{destructive_to_json(d), destructives_to_json(rest)}

def encode_diff_plan_json(fn_name: String, +plan: Diff.DiffPlan) -> String:
  +m : Mig.Migration = Diff.plan_migration(plan)
  ds : List<&2, Diff.DestructiveChange> = Diff.plan_destructive(plan)
  stmts : List<&2, Ast.SqlStmt> = Mig.par_compile_migration(m)
  val : Json.Val = Json.Obj{
    Con{(Json.utf8("version"), Json.Str{Json.utf8(Mig.migration_version(m))}),
      Con{(Json.utf8("name"), Json.Str{Json.utf8(Mig.migration_name(m))}),
        Con{(Json.utf8("filename"), Json.Str{Json.utf8(Mig.filename(m))}),
          Con{(Json.utf8("checksum"), Json.Str{Json.utf8(Mig.migration_checksum(m))}),
            Con{(Json.utf8("safe"), Json.Flag{Bool.not(Diff.has_destructive(plan))}),
              Con{(Json.utf8("destructive"), Json.Arr{destructives_to_json(ds)}),
                Con{(Json.utf8("sql"), Json.Str{Json.utf8(Emit.render_diff_sql_preview(plan))}),
                  Con{(Json.utf8("bend"), Json.Str{Json.utf8(Emit.emit_diff_bend(fn_name, plan))}),
                    Con{(Json.utf8("statements"), Json.Arr{stmts_to_json(stmts)}), Nil{}}}}}}}}}}
  }
  Bytes.to_string(Json.encode.bytes(val))
