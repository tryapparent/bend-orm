import Base
import ./compiler/ast.bend as Ast
import ./d1/decode.bend as Decode
import ./d1/client.bend as Client

def exec_batch_at(url: String, qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_batch_at(url, qs)

def exec_one_at(url: String, q: Ast.Query) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_one_at(url, q)

def exec_batch_env(env_var: String, fallback_url: String, qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_batch_env(env_var, fallback_url, qs)

def exec_one_env(env_var: String, fallback_url: String, q: Ast.Query) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_one_env(env_var, fallback_url, q)
