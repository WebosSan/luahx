package luahx.lexer;

class Lexer {
	public var source:String;
	private var _pos:Int = 0;

	public function new(source:String) {
		this.source = source;
	}

	public function tokenify():Array<Token> {
		_pos = 0;

		final tokens:Array<Token> = [];
		final sourceLenght:Int = source.length;

		while (_pos < sourceLenght) {
			var currentChar:String = peek();

			// -------- MULTI-CHARACTER OPERATORS --------
			var twoChars = currentChar + peek(1);
			if (["==", "~=", ">=", "<=", ".."].contains(twoChars)) {
				advance(); // consume el primero
				advance(); // consume el segundo
				tokens.push(TOperator(twoChars));
				continue;
			}

			// -------- WHITESPACE --------
			switch (currentChar) {
				case " ", "\n", "\t", "\r":
					advance();

				// -------- SINGLE-CHARACTER OPERATORS --------
				case "+", "-", "*", "/", "%", "^", "<", ">", "#", "=":
					tokens.push(TOperator(consumeAndAdvance()));

				// -------- DELIMITERS --------
				case "[", "]", "(", ")", "{", "}", ",":
					tokens.push(TDelimenter(consumeAndAdvance()));

				// -------- STRINGS --------
				case '"':
					tokens.push(TString(readString('"')));
				case "'":
					tokens.push(TString(readString("'")));

				// -------- IDENTIFIERS / NUMBERS / KEYWORDS --------
				default:
					tokenifyMultiCharacter(tokens);
			}
		}

		tokens.push(TEof);
		return tokens;
	}

	private function readString(quote:String):String {
		advance(); // saltar comilla inicial
		var result = "";
		while (_pos < source.length) {
			if (peek() == quote) {
				advance(); // cerrar
				break;
			}
			result += consumeAndAdvance();
		}
		return result;
	}

	private function tokenifyMultiCharacter(tokens:Array<Token>) {
		final sourceLenght:Int = source.length;
		var result = "";

		while (_pos < sourceLenght && !isDelimeter() && !isOperatorStart(peek())) {
			result += consumeAndAdvance();
		}

		if (result == "")
			return;

		if (!Math.isNaN(Std.parseFloat(result)))
			tokens.push(TNumber(Std.parseFloat(result)));
		else if (isKeyword(result))
			tokens.push(TKeyword(result));
		else
			tokens.push(TIdentifier(result));
	}

	private function isDelimeter() {
		return [" ", "\n", "\t", "\r", "[", "]", "(", ")", "{", "}", ","].contains(peek());
	}

	private function isOperatorStart(c:String) {
		return ["+", "-", "*", "/", "%", "^", "<", ">", "#", "="].contains(c);
	}

	private function isKeyword(str:String) {
		return [
			"not", "and", "or",
			"else", "if", "repeat", "break",
			"elseif", "for", "in", "until",
			"do", "end", "function", "local",
			"then", "while", "return"
		].contains(str);
	}

	private function peek(?offset:Int = 0) {
		return if (_pos + offset < source.length) source.charAt(_pos + offset) else "";
	}

	private function advance() {
		_pos++;
	}

	private function consumeAndAdvance():String {
		var str:String = peek();
		advance();
		return str;
	}
}
