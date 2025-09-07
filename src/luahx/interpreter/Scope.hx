package luahx.interpreter;

import haxe.ds.StringMap;

class Scope {
	public var parent:Scope;
	public var variables:StringMap<Dynamic>;

	public var superClass:Dynamic;

	public function new(?parent:Scope) {
		this.parent = parent;
		if (parent != null) superClass = parent;

		variables = new StringMap();
	}

	public function setVariable(n:String, v:Dynamic) {
		if (superClass != null){
			if (Reflect.hasField(superClass, n)) Reflect.setProperty(superClass, n, v);
		}
		if (parent != null) {
			if (parent.exists(n)) {
				parent.setVariable(n, v);
				return;
			}
		}

		var field:Array<String> = n.split(".");

		if (field.length > 1) {
			var arr = field.copy();
			var last = arr.pop(); 
			var current:Dynamic = getVariable(arr.shift());

			for (part in arr) {
				current = Reflect.getProperty(current, part);
				if (current == null)
					return;
			}

			Reflect.setProperty(current, last, v);
			return;
		}

		variables.set(n, v);
	}

	public function getVariable(v:String):Null<Dynamic> {
		if (superClass != null){
			if (Reflect.hasField(superClass, v)) return Reflect.getProperty(superClass, v);
		}
		if (parent != null) {
			if (parent.exists(v))
				return parent.getVariable(v);
		}

		var field:Array<String> = v.split(".");

		function findIt(arr:Array<String>) {
			var current:Dynamic = getVariable(arr.shift());
			for (part in arr) {
				current = Reflect.getProperty(current, part);
				if (current == null)
					break;
			}
			return current;
		}

		if (field.length > 1)
			return findIt(field);

		return variables.get(v);
	}

	public function call(n:String, ?args:Array<Dynamic>) {
		var v:Dynamic = getVariable(n);
		if (!Reflect.isFunction(v)){
			throw "Cannot call a non-function value";
		}

		if (args != null){
			return Reflect.callMethod(null, v, args);
		}
		return v();
	}

	public function exists(v:String) {
		if (superClass != null){
			if (Reflect.hasField(superClass, v)) return true;
		}
		if (parent != null) {
			if (parent.exists(v))
				return true;
		}
		return variables.exists(v);
	}
}
