import Base
import ./compiler/ast.bend as Ast
import ./d1/batch.bend as B

def encode_stmts(stmts: List<&2, Ast.SqlStmt>) -> String:
  B.encode_stmts(stmts)

def encode_stmt(stmt: Ast.SqlStmt) -> String:
  B.encode_stmt(stmt)

def encode_batch(qs: List<&2, Ast.Query>) -> String:
  B.encode_batch(qs)

def encode_query(q: Ast.Query) -> String:
  B.encode_query(q)
