package luahx.parser;

import haxe.extern.EitherType;

enum Expr {
    EIdent(t:String, local:Bool);
    ENumber(n:Float);
    EString(s:String);
    ETable(v:Array<TableValue>);
    EBlock(b:Array<Expr>);

    ECall(v:String, args:Array<Expr>);
    EAccesor(n:Expr, v:Expr);
    EFunction(n:Null<String>, args:Array<String>, body:Expr);

    EIf(expression:Expr, body:Expr, elifs:Array<Expr>, ?elseExpr:Expr);
    Elif(expression:Expr, body:Expr);
    EWhile(condition:Expr, body:Expr);

    EReturn(e:Expr);

    EBinop(l:Expr, o:String, r:Expr);
    EUnary(o:String, v:Expr);
}

typedef TableValue = {name:EitherType<Expr, Dynamic>, v:Expr}