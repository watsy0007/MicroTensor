module AOTCases (cases, programs) where

import qualified MicroTensor as M
import qualified MicroTensor.Compile.AOT as A
import ValidateC31 (model)
import ValidateM10 (dims)

cases :: [(String, M.Expr -> M.Expr)]
cases =
    [("identity",id), ("constant",const 7), ("view",M.transpose),
     ("broadcast",\x -> x + M.vector [1,2]),
     ("reduce",\x -> M.sum 1 (x*x)),
     ("row",\x -> x + M.sum 1 (x*x)),
     ("matmul",\x -> M.matmul x (M.transpose x)),
     ("signed",\x -> 1/x)] ++
    [(pass,model "plain" pass 2) | pass <- ["forward","loss","grad"]]

programs :: [A.Program]
programs = [either error id (A.compile dims f) | (_,f) <- cases]
