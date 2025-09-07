package luahx.test;

import haxe.Resource;

class Test {
    static function main(){
        var script:LuaScript = new LuaScript(Resource.getString("test.lua"));
        script.execute();
    }
}