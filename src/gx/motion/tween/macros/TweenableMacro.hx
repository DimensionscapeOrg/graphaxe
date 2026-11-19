package gx.motion.tween.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
#end

/**
 * Makes a class {@link gx.motion.tween.Tweenable} from its `@:tween` fields.
 *
 * Every class that implements `Tweenable`, and every subclass of one, runs this. For each field marked `@:tween` it
 * writes the property's id as a constant (`fadeAmount` becomes `FADE_AMOUNT`), reads and writes it in
 * `getTweenValue`/`setTweenValue` (one switch each, the rest handed to the parent's), finds it by name in
 * `findTweenProperty` and lists it in `listTweenProperties`, the two an editor and saved timelines use.
 *
 * - `@:tween var fadeAmount:Float;` a number, its id counted on from the parent's ids, so a subclass never collides.
 * - `@:tween(color) var tint:Int;` an `0xAARRGGBB` colour, blended per channel; `@:tween(angle)` and
 *   `@:tween(angleDegrees)` turn the short way round.
 * - `@:tween(TweenProperty.X) public var x:Float;` a fixed id: the display and sound properties keep theirs everywhere.
 *
 * A field with a setter is written through it, so a property whose change has work to do (`set_gradientY`) does it.
 * A class that writes the two methods itself, with no `@:tween` field, is left as it is.
 */
class TweenableMacro
{
	#if macro
	private static inline var NEXT_META:String = ":tweenNextId";
	private static inline var FIRST_CUSTOM:Int = 1000;
	private static inline var KIND_SHIFT:Int = 24;

	public static macro function build():Array<Field>
	{
		var fields = Context.getBuildFields();
		var localClass = Context.getLocalClass();
		if (localClass == null) return null;
		var cls = localClass.get();
		if (cls.isInterface) return null;

		var marked:Array<{field:Field, meta:MetadataEntry}> = [];
		for (field in fields)
		{
			if (field.meta == null) continue;
			for (entry in field.meta) if (entry.name == ":tween") marked.push({field: field, meta: entry});
		}

		var inherited = ancestorIsTweenable(cls);
		if (marked.length == 0)
		{
			if (inherited) return null;
			// Written by hand: the editor's two methods, if left out, find and list nothing
			if (!hasField(fields, "findTweenProperty")) fields.push(findMethod([], false));
			if (!hasField(fields, "listTweenProperties")) fields.push(listMethod([], false));
			return fields;
		}

		for (name in ["getTweenValue", "setTweenValue", "findTweenProperty", "listTweenProperties"])
		{
			if (hasField(fields, name))
			{
				Context.error('${cls.name} marks fields @:tween and writes $name itself: leave $name to @:tween', Context.currentPos());
			}
		}

		var next = inheritedNextId(cls);
		var properties:Array<Property> = [];
		for (entry in marked)
		{
			var property = describe(entry.field, entry.meta);
			if (property.id == null)
			{
				var constant = constantName(entry.field.name);
				if (hasField(fields, constant))
				{
					Context.error('${cls.name}.$constant exists already: @:tween would name ${entry.field.name}\'s id that', entry.field.pos);
				}
				var value = (property.kind << KIND_SHIFT) | next++;
				fields.push({
					name: constant,
					doc: 'The tween id of `${entry.field.name}`.',
					access: [APublic, AStatic, AInline, AFinal],
					kind: FVar(macro :gx.motion.tween.TweenProperty, macro $v{value}),
					pos: entry.field.pos
				});
				property.id = macro $i{constant};
			}
			properties.push(property);
		}
		cls.meta.add(NEXT_META, [macro $v{next}], cls.pos);

		fields.push(getMethod(properties, inherited));
		fields.push(setMethod(properties, inherited));
		fields.push(findMethod(properties, inherited));
		fields.push(listMethod(properties, inherited));
		return fields;
	}

	private static function describe(field:Field, meta:MetadataEntry):Property
	{
		var type:ComplexType = switch (field.kind)
		{
			case FVar(t, _): t;
			case FProp(get, set, t, _):
				if (get == "never" || set == "never" || set == "null")
				{
					Context.error('@:tween ${field.name} must be readable and writable', field.pos);
				}
				t;
			case FFun(_):
				Context.error('@:tween marks a variable or a property, not the function ${field.name}', field.pos);
				null;
		}
		if (type == null) Context.error('@:tween ${field.name} needs its type written (Float or Int)', field.pos);
		var isInt = switch (type)
		{
			case TPath({name: "Int", pack: []}): true;
			case TPath({name: "Float", pack: []}): false;
			default:
				Context.error('@:tween ${field.name} is a ${haxe.macro.ComplexTypeTools.toString(type)}: only Float and Int tween', field.pos);
				false;
		}
		if (field.access != null && field.access.indexOf(AStatic) >= 0)
		{
			Context.error('@:tween ${field.name} is static: tweens move an object\'s properties', field.pos);
		}

		var kind = 0;
		var id:Expr = null;
		if (meta.params != null && meta.params.length > 0)
		{
			var param = meta.params[0];
			switch (param.expr)
			{
				case EConst(CIdent("color")): kind = 1;
				case EConst(CIdent("angle")): kind = 2;
				case EConst(CIdent("angleDegrees")): kind = 3;
				default: id = param;
			}
		}
		return {name: field.name, id: id, kind: kind, isInt: isInt, pos: field.pos};
	}

	private static function getMethod(properties:Array<Property>, inherited:Bool):Field
	{
		var cases:Array<Case> = [];
		for (property in properties)
		{
			var read = fieldOf(property.name);
			cases.push({values: [property.id], expr: read});
		}
		var fallback = inherited ? macro super.getTweenValue(property) : macro 0.0;
		var body = {expr: ESwitch(macro property, cases, fallback), pos: Context.currentPos()};
		return method("getTweenValue", [arg("property", macro :gx.motion.tween.TweenProperty)], macro :Float, macro return $body, inherited,
			"A property by tween id, from its `@:tween` field; see `gx.motion.tween.Tweenable`.");
	}

	private static function setMethod(properties:Array<Property>, inherited:Bool):Field
	{
		var cases:Array<Case> = [];
		for (property in properties)
		{
			var target = fieldOf(property.name);
			var write = property.isInt ? macro $target = Std.int(value) : macro $target = value;
			cases.push({values: [property.id], expr: write});
		}
		var fallback = inherited ? macro super.setTweenValue(property, value) : macro {};
		var body = {expr: ESwitch(macro property, cases, fallback), pos: Context.currentPos()};
		return method("setTweenValue", [arg("property", macro :gx.motion.tween.TweenProperty), arg("value", macro :Float)], macro :Void, body,
			inherited, "Sets a property by tween id, through its `@:tween` field; see `gx.motion.tween.Tweenable`.");
	}

	private static function findMethod(properties:Array<Property>, inherited:Bool):Field
	{
		var cases:Array<Case> = [];
		for (property in properties)
		{
			var name:String = property.name;
			cases.push({values: [macro $v{name}], expr: property.id});
		}
		var fallback = inherited ? macro super.findTweenProperty(name) : macro gx.motion.tween.TweenProperty.NONE;
		var body = properties.length > 0 ? {expr: ESwitch(macro name, cases, fallback), pos: Context.currentPos()} : fallback;
		return method("findTweenProperty", [arg("name", macro :String)], macro :gx.motion.tween.TweenProperty, macro return $body, inherited,
			"The tween id of the property named `name`, or `TweenProperty.NONE`; see `gx.motion.tween.Tweenable`.");
	}

	private static function listMethod(properties:Array<Property>, inherited:Bool):Field
	{
		var pushes:Array<Expr> = inherited ? [macro super.listTweenProperties(into)] : [];
		for (property in properties)
		{
			var name = property.name;
			var id = property.id;
			pushes.push(macro into.push({name: $v{name}, property: $id}));
		}
		return method("listTweenProperties", [arg("into", macro :Array<gx.motion.tween.TweenPropertyInfo>)], macro :Void, macro $b{pushes},
			inherited, "Adds every tweenable property, the parent's first; see `gx.motion.tween.Tweenable`.");
	}

	private static function method(name:String, args:Array<FunctionArg>, ret:ComplexType, body:Expr, isOverride:Bool, doc:String):Field
	{
		var access = [APublic];
		if (isOverride) access.push(AOverride);
		return {
			name: name,
			doc: doc,
			access: access,
			kind: FFun({args: args, ret: ret, expr: body}),
			pos: Context.currentPos()
		};
	}

	private static function fieldOf(name:String):Expr
	{
		return {expr: EField(macro this, name), pos: Context.currentPos()};
	}

	private static inline function arg(name:String, type:ComplexType):FunctionArg
	{
		return {name: name, type: type};
	}

	/** `true` when a superclass already implements `Tweenable`, so this class overrides its methods. */
	private static function ancestorIsTweenable(cls:ClassType):Bool
	{
		var current = cls.superClass;
		while (current != null)
		{
			var ancestor = current.t.get();
			for (implemented in ancestor.interfaces)
			{
				if (implementsTweenable(implemented.t.get())) return true;
			}
			current = ancestor.superClass;
		}
		return false;
	}

	private static function implementsTweenable(iface:ClassType):Bool
	{
		if (iface.pack.join(".") == "gx.motion.tween" && iface.name == "Tweenable") return true;
		for (parent in iface.interfaces) if (implementsTweenable(parent.t.get())) return true;
		return false;
	}

	/** The first id this class's own properties take: one past the nearest ancestor's last. */
	private static function inheritedNextId(cls:ClassType):Int
	{
		var current = cls.superClass;
		while (current != null)
		{
			var ancestor = current.t.get();
			var entries = ancestor.meta.extract(NEXT_META);
			if (entries.length > 0)
			{
				switch (entries[0].params[0].expr)
				{
					case EConst(CInt(value)): return Std.parseInt(value);
					default:
				}
			}
			current = ancestor.superClass;
		}
		return FIRST_CUSTOM;
	}

	private static function constantName(field:String):String
	{
		var out = new StringBuf();
		for (i in 0...field.length)
		{
			var ch = field.charAt(i);
			var upper = ch.toUpperCase();
			if (i > 0 && ch == upper && ch != ch.toLowerCase()) out.add("_");
			out.add(upper);
		}
		return out.toString();
	}

	private static function hasField(fields:Array<Field>, name:String):Bool
	{
		for (field in fields) if (field.name == name) return true;
		return false;
	}
	#end
}

#if macro
private typedef Property =
{
	name:String,
	id:Expr,
	kind:Int,
	isInt:Bool,
	pos:Position
};
#end
