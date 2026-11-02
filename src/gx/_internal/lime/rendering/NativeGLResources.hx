package gx._internal.lime.rendering;

#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
import gx.errors.StateError;
import haxe.ds.ObjectMap;
import lime._internal.backend.native.NativeCFFI;
import lime.graphics.opengl.GL.GLObject;
import lime.graphics.opengl.GL.GLObjectType;

/** Native names owned by one context generation. Never add borrowed resources.
 * Keep ownership until explicit deletion or loss, so GC cannot queue a deletion
 * for a name that a replacement context may reuse. This class issues no GL calls.
 */
@:access(lime.graphics.opengl.GLObject)
@:access(lime._internal.backend.native.NativeCFFI)
class NativeGLResources {
	private var objects:ObjectMap<GLObject, GLObjectType> = new ObjectMap();
	public var count(default, null):Int = 0;

	public function new() {}

	/** Add only names allocated by this owner; not GL binding-query results. */
	public function add(type:GLObjectType, object:GLObject):Void {
		if (object == null) return;
		var registered:GLObject = NativeCFFI.lime_gl_object_from_id(object.id, type);
		if (object.id == 0 || object.ptr == null || registered != object)
			throw new StateError("Native GL ownership requires a registered, owned handle.");
		if (objects.exists(object)) {
			if (objects.get(object) != type) throw new StateError("Native GL handle already has a different resource type.");
			return;
		}
		objects.set(object, type);
		count++;
	}

	/** Forget a name immediately after its normal explicit deletion. */
	public function remove(object:GLObject):Bool {
		if (object == null || !objects.remove(object)) return false;
		count--;
		return true;
	}

	public inline function contains(object:GLObject):Bool return object != null && objects.exists(object);
	public function snapshot():Array<GLObject> return [for (object in objects.keys()) object];
	public inline function typeOf(object:GLObject):GLObjectType return objects.get(object);

	/** Explicit deletion succeeded. Clear every alias as well as the owner entry. */
	public function retire(object:GLObject):Void {
		if (!remove(object)) return;
		object.id = 0;
		object.ptr = null;
		object.refs = null;
	}

	/** Call at loss, BEFORE any replacement-context allocations are registered.
	 * The namespace is already gone: unregister finalizers, then invalidate held
	 * aliases without deleting storage in whichever context happens to be current.
	 */
	public function abandon():Void {
		// Check the whole set before mutation. Late cleanup must not deregister a
		// replacement wrapper that now owns the same numeric name in Lime's map.
		for (object => type in objects) {
			var registered:GLObject = NativeCFFI.lime_gl_object_from_id(object.id, type);
			if (registered != null && registered != object)
				throw new StateError("Native GL names must be abandoned before replacement allocations.");
		}
		for (object in objects.keys()) {
			NativeCFFI.lime_gl_object_deregister(object);
			object.ptr = null;
			object.id = 0;
			object.refs = null;
		}
		objects.clear();
		count = 0;
	}
}
#end
