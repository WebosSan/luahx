package luahx.interpreter;

import haxe.ds.StringMap;
import luahx.parser.Expr;

class Interpreter {
	public var global:Scope;

	private var binops:StringMap<(Dynamic, Dynamic) -> Dynamic>;
	private var unops:StringMap<(Dynamic) -> Dynamic>;

	public function new(?parent:Scope) {
		global = new Scope(parent);
		binops = new StringMap();
		unops = new StringMap();

		global.setVariable('print', Reflect.makeVarArgs((f) -> {
			#if sys
			Sys.println(f.join(", "));
			#end

			#if js
			js.Browser.console.log(f.join(", "));
			#end
		}));

		global.setVariable('true', true);
		global.setVariable('false', false);
		global.setVariable('nil', null);

		binops.set("+", (l:Dynamic, r:Dynamic) -> l + r);
		binops.set("-", (l:Dynamic, r:Dynamic) -> l - r);
		binops.set("*", (l:Dynamic, r:Dynamic) -> l * r);
		binops.set("/", (l:Dynamic, r:Dynamic) -> l / r);
		binops.set("%", (l:Dynamic, r:Dynamic) -> l % r);
		binops.set("^", (l:Dynamic, r:Dynamic) -> Math.pow(l, r));

		binops.set("<", (l:Dynamic, r:Dynamic) -> l < r);
		binops.set(">", (l:Dynamic, r:Dynamic) -> l > r);

		binops.set("<=", (l:Dynamic, r:Dynamic) -> l <= r);
		binops.set(">=", (l:Dynamic, r:Dynamic) -> l >= r);
		binops.set("==", (l:Dynamic, r:Dynamic) -> l == r);
		binops.set("~=", (l:Dynamic, r:Dynamic) -> l == r);

		binops.set("..", (l:Dynamic, r:Dynamic) -> {
			if (!Std.isOfType(l, String)) {
				throw "Cannot concatenate a value expected: STRING.. VALUE not VALUE.. VALUE";
			}
			return l + r;
		});

		unops.set("not", (v:Dynamic) -> !v);
		unops.set("-", (v:Dynamic) -> -v);
		unops.set("#", (v:Dynamic) -> {
			try {
				return Lambda.count(v);
			} catch (e) {
				if (Reflect.isObject(v)) {
					return Reflect.fields(v).length;
				}
				return Std.string(v).length;
			}
		});
	}

	public function execute(ast:Expr) {
		var value:Value = executeNode(ast, global);
		return value.val;
	}

	private function executeNode(expr:Expr, scope:Scope):Value {
		switch (expr) {
			case EBlock(b):
				var last:Value = {type: Value, val: null};
				for (e in b) {
					var v = executeNode(e, scope);
					if (v.type.equals(Return)) {
						return v;
					}
					last = v;
				}
				return last;
			
			case EWhile(c, body):
				var value:Value = executeNode(c, scope);
				if (!Std.isOfType(value.val, Bool))
					throw "Cannot use not boolean values as while conditions";
				var condition:Bool = cast value.val;
				var lastEvaluated:Dynamic = null;
				var currentType:ValueType = value.type;

				if (!condition){
					return {type: Value, val: null};
				}

				while (condition){
					var res = executeNode(body, new Scope(scope));
					if (res.type.equals(Return))
						return res;
					lastEvaluated = res;
					condition = executeNode(c, scope).val;
				}
				return lastEvaluated;

			case EIf(expression, body, elifs, elseExpr):
				var value:Value = executeNode(expression, scope);
				if (!Std.isOfType(value.val, Bool))
					throw "Cannot use not boolean values as if conditions";
				var condition:Bool = cast value.val;
				var lastEvaluated:Dynamic = null;
				var currentType:ValueType = value.type;

				var executed:Bool = false;

				if (condition) {
					var res = executeNode(body, new Scope(scope));
					if (res.type.equals(Return))
						return res;
					lastEvaluated = res.val;
					executed = true;
				} else {
					for (elif in elifs) {
						var cond:Value = executeNode(elif.getParameters()[0], scope);
						if (!Std.isOfType(cond.val, Bool))
							throw "Cannot use not boolean values as else if conditions";
						currentType = cond.type;
						if (cond.val) {
							var res = executeNode(elif.getParameters()[1], new Scope(scope));
							if (res.type.equals(Return))
								return res;
							lastEvaluated = res.val;
							executed = true;
							break;
						}
					}
				}

				if (!executed && elseExpr != null) {
					var res = executeNode(elseExpr, new Scope(scope));
					if (res.type.equals(Return))
						return res;
					lastEvaluated = res.val;
				}

				return {type: currentType, val: lastEvaluated};

			case EUnary(o, v):
				var value:Dynamic = executeNode(v, scope).val;
				return {type: Value, val: unops.get(o)(value)}
			case EBinop(l, o, r):
				if (o == "=") {
					if (l.getName() != "EIdent") {
						throw "Lua Error: You cant set a non-variable";
					}
					var isLocal:Bool = l.getParameters()[1];
					final v:Dynamic = executeNode(r, scope).val;
					(isLocal ? scope : global).setVariable(l.getParameters()[0], v);
					return {type: Value, val: v};
				}
				var lv = executeNode(l, scope).val;
				var rv = executeNode(r, scope).val;
				return {type: Value, val: binops.get(o)(lv, rv)};
			case ENumber(n):
				return {type: Value, val: n};
			case EString(s):
				return {type: Value, val: s};
			case EIdent(t, local):
				return {type: Value, val: scope.getVariable(t)};
			case EReturn(e):
				return {type: Return, val: executeNode(e, scope).val};
			case ECall(v, args):
				return {type: Value, val: scope.call(v, luaToHaxe(args, scope))};
			case EAccesor(n, v):
				var name:Dynamic = executeNode(n, scope).val;
				var value:String = Std.string(executeNode(v, scope).val);

				return {type: Value, val: Reflect.field(name, value)};
			case ETable(v):
				var obj:Dynamic = {};
				for (value in v) {
					var name:String = if (Reflect.isEnumValue(value.name)) Std.string(executeNode(value.name, scope).val) else Std.string(value.name);
					var value:Dynamic = executeNode(value.v, scope).val;
					Reflect.setField(obj, name, value);
				}
				return {type: Value, val: obj};
			case EFunction(n, args, body):
				var f = (g:Array<Dynamic>) -> {
					var scope:Scope = new Scope(scope);
					for (i in 0...args.length) {
						scope.setVariable(args[i], g[i]);
					}
					var v = executeNode(body, scope);
					if (v.type.equals(Return))
						return v.val;
					return null;
				};

				var func = Reflect.makeVarArgs(f);

				if (n != null)
					scope.setVariable(n, func);

				return {type: Value, val: func};
			default:
				throw "Expression not handled: " + expr;
		}
	}

	private function luaToHaxe(v:Array<Expr>, scope:Scope) {
		var values:Array<Dynamic> = [];
		for (e in v) {
			values.push(executeNode(e, scope).val);
		}
		return values;
	}
}

typedef Value = {type:ValueType, val:Dynamic};
