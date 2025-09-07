package luahx;

import luahx.interpreter.Scope;
import luahx.interpreter.Interpreter;
import luahx.parser.Parser;

class LuaScript {
	public var src:String;

	public var parser:Parser;
	public var interpreter:Interpreter;

	public var scope(get, set):Scope;

	public function new(src:String) {
		#if sys
		if (sys.FileSystem.exists(src))
			src = sys.io.File.getContent(src);
		#end
		this.src = src;

		parser = new Parser();
		interpreter = new Interpreter();

		scope.setVariable('import', function(n:String, ?alias:String) {
			var daClass:Class<Dynamic> = Type.resolveClass(n);
			var daName:String = if (alias != null) alias else Type.getClassName(daClass);

			var fields:Array<String> = Type.getClassFields(daClass);

			var classInstance:Dynamic = {};

			for (field in fields) {
				Reflect.setField(classInstance, field, Reflect.field(daClass, field));
			}

			Reflect.setField(classInstance, "new", Reflect.makeVarArgs((f) -> {
				return Type.createInstance(daClass, f);
			}));

			interpreter.global.setVariable(daName, classInstance);

			return classInstance;
		});
	}

	public function execute():Dynamic {
		return interpreter.execute(parser.parse(src));
	}

	private function set_scope(v:Scope):Scope {
		return this.interpreter.global = v;
	}

	private function get_scope():Scope {
		return this.interpreter.global;
	}
}
