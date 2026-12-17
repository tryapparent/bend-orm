import Base

# Balanced fork-join tree for Data-kinded (&2) collections.
# Turning linear lists into balanced binary trees lets native Bend2 fork
# independent subtrees across CPU cores via `a b = f(left) f(right)`.
type ParTree<-A: Data> is Data:
  PTLeaf{value: A}
  PTNode{left: ParTree<A>, right: ParTree<A>}

def chunk_leaves(-A: Data, +chunk_size: Nat, xs: List<&2, A>, rem: Nat, cur: List<&2, A>) -> List<&2, ParTree<List<&2, A>>>:
  match xs:
    case Nil{}:
      match cur:
        case Nil{}: Nil{}
        case Con{h, t}: Con{PTLeaf{List.reverse(&2, A, Con{h, t})}, Nil{}}
    case Con{h, t}:
      match rem:
        case 0n:
          Con{PTLeaf{List.reverse(&2, A, cur)}, chunk_leaves(A, chunk_size, t, chunk_size, Con{h, Nil{}})}
        case 1n+p:
          chunk_leaves(A, chunk_size, t, p, Con{h, cur})

def pair_up(-A: Data, trees: List<&2, ParTree<A>>) -> List<&2, ParTree<A>>:
  match trees:
    case Nil{}: Nil{}
    case Con{a, Nil{}}: Con{a, Nil{}}
    case Con{a, Con{b, rest}}: Con{PTNode{a, b}, pair_up(A, rest)}

def merge_levels(-A: Data, fuel: Nat, trees: List<&2, ParTree<List<&2, A>>>) -> ParTree<List<&2, A>>:
  match fuel:
    case 0n:
      match trees:
        case Nil{}: PTLeaf{Nil{}}
        case Con{only, _}: only
    case 1n+left:
      match trees:
        case Nil{}: PTLeaf{Nil{}}
        case Con{only, Nil{}}: only
        case Con{a, Con{b, rest}}:
          merge_levels(A, left, pair_up(List<&2, A>, Con{a, Con{b, rest}}))

def chunk_tree(-A: Data, +chunk_size: Nat, xs: List<&2, A>) -> ParTree<List<&2, A>>:
  merge_levels(A, 32n, chunk_leaves(A, chunk_size, xs, chunk_size, Nil{}))

def par_reduce(~A: Data, ~B: Data, ~leaf: A -> B, ~combine: B -> B -> B, tree: ParTree<A>) -> B:
  match tree:
    case PTLeaf{value}: leaf(value)
    case PTNode{left, right}:
      a b = par_reduce(~A, ~B, ~leaf, ~combine, left) par_reduce(~A, ~B, ~leaf, ~combine, right)
      combine(a, b)

def par_batch(~A: Data, ~B: Data, ~leaf: List<&2, A> -> B, ~combine: B -> B -> B, chunk_size: Nat, xs: List<&2, A>) -> B:
  par_reduce(~List<&2, A>, ~B, ~leaf, ~combine, chunk_tree(A, chunk_size, xs))

def par_reduce_ctx(~C: Data, ~A: Data, ~B: Data, ~leaf: C -> A -> B, ~combine: B -> B -> B, +ctx: C, tree: ParTree<A>) -> B:
  match tree:
    case PTLeaf{value}: leaf(ctx, value)
    case PTNode{left, right}:
      a b = par_reduce_ctx(~C, ~A, ~B, ~leaf, ~combine, ctx, left) par_reduce_ctx(~C, ~A, ~B, ~leaf, ~combine, ctx, right)
      combine(a, b)

def par_batch_ctx(~C: Data, ~A: Data, ~B: Data, ~leaf: C -> List<&2, A> -> B, ~combine: B -> B -> B, chunk_size: Nat, +ctx: C, xs: List<&2, A>) -> B:
  par_reduce_ctx(~C, ~List<&2, A>, ~B, ~leaf, ~combine, ctx, chunk_tree(A, chunk_size, xs))
