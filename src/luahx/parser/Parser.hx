package luahx.parser;

import luahx.lexer.Lexer;
import luahx.lexer.Token;
import haxe.extern.EitherType;
import luahx.parser.Expr;

typedef ExpressionParser = (id:Int) -> Expr;

class Parser {
	private var expressionParsers:Array<ExpressionParser>;
	private var _tokens:Array<Token>;
	private var _pos:Int;

	public function new() {
		expressionParsers = [
			parseReturn,
			parseIf,
			parseWhile,
			parseSet,
			parseLogicalOr,
			parseLogicalAnd,
			parseEquality, // == ~= < > <= >=
			parseConcatenation, // ..
			parseAdditive,
			parseMultiplicative,
			parseUnary,
			parseExpo,
			parseFunction,
			parseTable,
			parsePrimitive
		];
	}

	public function parse(src:EitherType<String, Array<Token>>) {
		_pos = 0;
		_tokens = if (Std.isOfType(src, String)) new Lexer(src).tokenify() else src;

		var body:Expr = EBlock([]);

		while (!peek().equals(TEof)) {
			body.getParameters()[0].push(getExprParser(0));
		}

		return body;
	}

	private function parseReturn(id:Int):Expr {
		if (peek().equals(TKeyword("return"))) {
			advance();
			var ret:Expr = EReturn(getExprParser(id));
			if (!peek().equals(TEof))
				throw "Expected TEof after return";
			return ret;
		}
		return getExprParser(id + 1);
	}

	private function parseUnary(id:Int):Expr {
		switch (peek()) {
			case TOperator("#"), TKeyword("not"), TOperator("-"):
				var op:String = peek().getParameters()[0];
				advance();
				return EUnary(op, getExprParser(id));
			default:
				return getExprParser(id + 1);
		}
	}

	private function parseConcatenation(id:Int):Expr {
		var left:Expr = getExprParser(id + 1);
		if (peek().equals(TOperator(".."))) {
			var op:String = peek().getParameters()[0];
			advance();
			return EBinop(left, op, getExprParser(id + 1));
		}
		return left;
	}

	private function parseExpo(id:Int):Expr {
		var left:Expr = getExprParser(id + 1);
		if (peek().equals(TOperator("^"))) {
			var op:String = peek().getParameters()[0];
			advance();
			return EBinop(left, op, getExprParser(id + 1));
		}
		return left;
	}

	private function parseMultiplicative(id:Int):Expr {
		var left:Expr = getExprParser(id + 1);
		if (peek().equals(TOperator("*")) || peek().equals(TOperator("/")) || peek().equals(TOperator("%"))) {
			var op:String = peek().getParameters()[0];
			advance();
			return EBinop(left, op, getExprParser(id));
		}
		return left;
	}

	private function parseAdditive(id:Int):Expr {
		var left:Expr = getExprParser(id + 1);
		if (peek().equals(TOperator("+")) || peek().equals(TOperator("-")) || peek().equals(TOperator(".."))) {
			var op:String = peek().getParameters()[0];
			advance();
			return EBinop(left, op, getExprParser(id));
		}
		return left;
	}

	private function parseEquality(id:Int):Expr {
		var left:Expr = getExprParser(id + 1);
		if (peek().equals(TOperator(">")) || peek().equals(TOperator("<")) || peek().equals(TOperator(">=")) || peek().equals(TOperator("<="))
			|| peek().equals(TOperator("==")) || peek().equals(TOperator("~="))) {
			var op:String = peek().getParameters()[0];
			advance();
			return EBinop(left, op, getExprParser(id + 1));
		}
		return left;
	}

	private function parseLogicalAnd(id:Int):Expr {
		var left:Expr = getExprParser(id + 1);
		if (peek().equals(TKeyword("and"))) {
			advance();
			return EBinop(left, "and", getExprParser(id + 1));
		}
		return left;
	}

	private function parseSet(id:Int):Expr {
		var left:Expr = getExprParser(id + 1);
		if (peek().equals(TOperator("="))) {
			advance();
			return EBinop(left, "=", getExprParser(id + 1));
		}
		return left;
	}

	private function parseLogicalOr(id:Int):Expr {
		var left:Expr = getExprParser(id + 1);
		if (peek().equals(TKeyword("or"))) {
			advance();
			return EBinop(left, "or", getExprParser(id + 1));
		}
		return left;
	}

	private function parseIf(id:Int):Expr {
		if (peek().equals(TKeyword("if"))) {
			advance();
			var condition:Expr = getExprParser();
			expect(TKeyword("then"));

			var thenTokens:Array<Token> = collectBlock(["elseif", "else", "end"]);
			var thenBlock:Expr = new Parser().parse(thenTokens);

			var elifs:Array<Expr> = [];
			while (peek().equals(TKeyword("elseif"))) {
				advance();
				var elifCond:Expr = getExprParser();
				expect(TKeyword("then"));

				var elifTokens:Array<Token> = collectBlock(["elseif", "else", "end"]);
				var elifBlock:Expr = new Parser().parse(elifTokens);

				elifs.push(Elif(elifCond, elifBlock));
			}

			var elseBlock:Expr = null;
			if (peek().equals(TKeyword("else"))) {
				advance();
				var elseTokens:Array<Token> = collectBlock(["end"]);
				elseBlock = new Parser().parse(elseTokens);
			}

			expect(TKeyword("end"));

			return EIf(condition, thenBlock, elifs, elseBlock);
		}
		return getExprParser(id + 1);
	}

	private function parseWhile(id:Int):Expr {
		if (peek().equals(TKeyword("while"))) {
			advance();
			var condition:Expr = getExprParser(id + 1);
			expect(TKeyword("do"));

			var exprs:Array<Token> = collectBlock(["end"]);
			expect(TKeyword("end"));

			return EWhile(condition, new Parser().parse(exprs));
		}
		return getExprParser(id + 1);
	}

	private function parseFunction(id:Int):Expr {
		if (peek().equals(TKeyword("function"))) {
			advance();
			var name:String = null;
			if (peek().getName() == "TIdentifier") {
				name = consume().getParameters()[0];
			}
			expect(TDelimenter("("));
			var args:Array<String> = [];
			while (!peek().equals(TEof)) {
				if (peek().equals(TDelimenter(")")))
					break;
				if (peek().equals(TDelimenter(","))) {
					advance();
					if (peek().equals(TDelimenter(")")))
						throw "Expected a value after ,";
				}
				args.push(expect("TIdentifier").getParameters()[0]);
			}
			expect(TDelimenter(")"));

			var bodyTokens:Array<Token> = collectBlock(["end"]);
			expect(TKeyword("end"));

			return EFunction(name, args, new Parser().parse(bodyTokens));
		}
		return getExprParser(id + 1);
	}

	private function parseTable(id:Int):Expr {
		if (peek().equals(TDelimenter("{"))) {
			advance();
			var args:Array<TableValue> = [];
			var current:Int = 0;
			while (true) {
				if (peek().equals(TDelimenter("}"))) {
					break;
				}
				var name:EitherType<Dynamic, Expr> = current;
				var value;

				if (peek().equals(TDelimenter("["))) {
					advance();
					name = getExprParser(id + 1);
					expect(TDelimenter("]"));
					expect(TOperator("="));
					value = getExprParser(expressionParsers.indexOf(parseLogicalOr));
					args.push({name: name, v: value});
				} else {
					if (peek(1).equals(TOperator("="))) {
						name = expect("TIdentifier").getParameters()[0];
						advance();
						value = getExprParser(expressionParsers.indexOf(parseLogicalOr));
					} else {
						value = getExprParser(expressionParsers.indexOf(parseLogicalOr));
					}
					args.push({name: name, v: value});
				}

				if (peek().equals(TDelimenter(",")))
					advance();

				current++;
			}
			expect(TDelimenter("}"));
			return ETable(args);
		}
		return getExprParser(id + 1);
	}

	private function parsePrimitive(i:Int):Expr {
		var isLocal:Bool = false;
		if (peek().equals(TKeyword("local"))) {
			advance();
			if (peek().getName() != "TIdentifier")
				throw "Expected a identifier after local";
			isLocal = true;
		}
		return switch (peek()) {
			case TNumber(f):
				advance();
				ENumber(f);
			case TString(s):
				advance();
				EString(s);
			case TIdentifier(id):
				advance();

				var expr:Expr = EIdent(id, isLocal);

				while (true) {
					if (peek().equals(TDelimenter("("))) {
						// llamada a función
						advance();
						var args:Array<Expr> = [];
						while (!peek().equals(TEof)) {
							if (peek().equals(TDelimenter(")")))
								break;
							if (peek().equals(TDelimenter(","))) {
								advance();
								if (peek().equals(TDelimenter(")"))) {
									throw "Expected a value after ,";
								}
							}
							args.push(getExprParser());
						}
						expect(TDelimenter(")"));
						expr = ECall(expr.getParameters()[0], args);
					} else if (peek().equals(TDelimenter("["))) {
						// acceso con índice
						advance();
						var index:Expr = getExprParser(i);
						expect(TDelimenter("]"));
						expr = EAccesor(expr, index);
					} else if (peek().equals(TDelimenter("."))) {
						advance();
						switch peek() {
							case TIdentifier(field):
								advance();
								expr = EAccesor(expr, EString(field));
							default:
								throw "Expected identifier after '.'";
						}
					} else {
						break;
					}
				}

				return expr;
			default:
				throw "LUA ERROR: Token Not Supported: " + peek();
		}
	}

	private function getExprParser(id:Int = 0):Expr {
		return expressionParsers[id](id);
	}

	private function peek(?offset:Int = 0) {
		return _tokens[_pos + offset];
	}

	private function consume() {
		advance();
		return _tokens[_pos - 1];
	}

	private function expect(e:EitherType<Token, String>) {
		if (Reflect.isEnumValue(e)) {
			if (!peek().equals(e))
				throw "Expected expression: " + e;
		} else {
			if (peek().getName() != e)
				throw "Expected expression: " + e;
		}
		return consume();
	}

	private function advance() {
		_pos++;
	}

	private function collectBlock(stoppers:Array<String>):Array<Token> {
		var tokens:Array<Token> = [];
		var depth = 0;

		while (!peek().equals(TEof)) {
			// apertura de bloques anidados
			if (peek().equals(TKeyword("if")) || peek().equals(TKeyword("while")) || peek().equals(TKeyword("function")) || peek().equals(TKeyword("do"))) {
				depth++;
			}
			// cierre de bloques
			else if (peek().equals(TKeyword("end"))) {
				if (depth == 0 && stoppers.contains("end"))
					break;
				depth--;
			}
			// otros stoppers (else, elseif)
			else if (depth == 0 && peek().match(TKeyword(_)) && stoppers.contains(peek().getParameters()[0])) {
				break;
			}

			tokens.push(consume());
		}

		tokens.push(TEof);
		return tokens;
	}
}
