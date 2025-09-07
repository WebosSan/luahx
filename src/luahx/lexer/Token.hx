package luahx.lexer;

enum Token {
    TIdentifier(id:String);
    TNumber(f:Float);
    TString(s:String);
    TOperator(o:String);
    TSpecial(s:String);
    TDelimenter(d:String);
    TKeyword(k:String);
    TEof;
}