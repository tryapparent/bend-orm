import Base
import bend-kit-bytes@0.3.3.3/bytes.bend as Bytes
import bend-kit-json@0.7.3.2/json.bend as Json
import ../compiler/ast.bend as Ast
import ../compiler/compile.bend as Compile

def val_to_json(val: Ast.Val) -> Json.Val:
  match val:
    case Ast.VNull{}: Json.Null{}
    case Ast.VText{s}: Json.Str{Json.utf8(s)}
    case Ast.VNat{n}: Json.Num{Json.utf8(Nat.show(n))}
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

def encode_stmts(stmts: List<&2, Ast.SqlStmt>) -> String:
  Bytes.to_string(Json.encode.bytes(batch_val(stmts)))

def encode_stmt(stmt: Ast.SqlStmt) -> String:
  encode_stmts([stmt])

# Uses fork-join parallel compilation across multi-statement batches.
def encode_batch(qs: List<&2, Ast.Query>) -> String:
  encode_stmts(Compile.par_compile_all(qs))

def encode_query(q: Ast.Query) -> String:
  encode_stmt(Compile.compile(q))
