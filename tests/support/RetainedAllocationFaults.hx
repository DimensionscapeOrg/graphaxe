package support;

import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLUniformLocation;
import lime.graphics.opengl.GLVertexArrayObject;

/** Test-only wrappers around real GL entry points; no production injection hooks. */
@:access(lime.graphics.opengl.GL)
class RetainedAllocationFaults
{
	public var triggered = false;
	public var error:Dynamic = {message:"Injected retained allocation failure"};
	public var buffers:Array<GLBuffer> = [];
	public var deletedBuffers:Array<GLBuffer> = [];
	public var arrays:Array<GLVertexArrayObject> = [];
	public var deletedArrays:Array<GLVertexArrayObject> = [];
	public var programs:Array<GLProgram> = [];
	public var deletedPrograms:Array<GLProgram> = [];
	public var restore:Void->Void;
	var method:String;
	var failCall:Int;
	var nullResult:Bool;
	public var calls(default,null) = 0;
	public var trackPrograms(default,null):Bool = false;
	function new(method:String, failCall:Int, nullResult:Bool) { this.method=method; this.failCall=failCall; this.nullResult=nullResult; }
	public function fail(name:String):Bool {
		if (name != method || ++calls != failCall) return false;
		triggered=true;
		if (!nullResult) throw error;
		return true;
	}
	public static function install(method:String, failCall:Int, nullResult:Bool, trackPrograms:Bool = false, ?instancingExtension:Dynamic):RetainedAllocationFaults
	{
		var fault = new RetainedAllocationFaults(method, failCall, nullResult);
		fault.trackPrograms = trackPrograms;
		#if (js && html5)
		var native:Dynamic = GL.context, originals:Map<String,Dynamic> = [];
		for (name in ["createBuffer", "deleteBuffer", "bindBuffer", "bufferData", "bufferSubData", "createProgram", "deleteProgram", "getUniformLocation", "getAttribLocation", "createVertexArray", "deleteVertexArray", "bindVertexArray", "enableVertexAttribArray", "vertexAttribPointer", "vertexAttribDivisor", "drawArrays", "drawArraysInstanced", "drawElements"]) {
			var original:Dynamic=Reflect.field(native,name);if(!Reflect.isFunction(original))continue; originals.set(name,original);
			Reflect.setField(native,name,Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				if (fault.fail(name)) return null;
				var value:Dynamic=Reflect.callMethod(native,original,args);
				if(name=="createBuffer" && value!=null)fault.buffers.push(value);
				if(name=="deleteBuffer" && args[0]!=null)fault.deletedBuffers.push(args[0]);
				if(fault.trackPrograms && name=="createProgram" && value!=null)fault.programs.push(value);
				if(fault.trackPrograms && name=="deleteProgram" && args[0]!=null)fault.deletedPrograms.push(args[0]);
				if(name=="createVertexArray" && value!=null)fault.arrays.push(value);
				if(name=="deleteVertexArray" && args[0]!=null)fault.deletedArrays.push(args[0]);
				return value;
			}));
		}
		var extensionOriginals:Map<String,Dynamic> = [];
		if (instancingExtension != null) for (base in ["vertexAttribDivisor", "drawArraysInstanced"]) for (suffix in ["ANGLE", "EXT", ""]) {
			var name=base+suffix,original:Dynamic=Reflect.field(instancingExtension,name);
			if (!Reflect.isFunction(original)) continue;
			extensionOriginals.set(name,original);
			Reflect.setField(instancingExtension,name,Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				if(fault.fail(base))return null;
				return Reflect.callMethod(instancingExtension,original,args);
			}));
		}
		fault.restore=function() {
			for(name=>original in originals)Reflect.setField(native,name,original);
			for(name=>original in extensionOriginals)Reflect.setField(instancingExtension,name,original);
		};
		#elseif (cpp && lime_cffi && !macro)
		var previous=GL.context;
		GL.context=new RetainedFaultNativeContext(fault);
		fault.restore=function()GL.context=previous;
		#else
		throw "Retained allocation injection requires WebGL or native CFFI";
		#end
		return fault;
	}
	public function allReleasedOnce():Bool {
		for(buffer in buffers) {var count=0;for(deleted in deletedBuffers)if(deleted==buffer)count++;if(count!=1)return false;}
		for(array in arrays) {var count=0;for(deleted in deletedArrays)if(deleted==array)count++;if(count!=1)return false;}
		for(program in programs) {var count=0;for(deleted in deletedPrograms)if(deleted==program)count++;if(count!=1)return false;}
		return true;
	}
	public function releaseRemaining():Void {
		for(array in arrays)if(deletedArrays.indexOf(array)<0)GL.deleteVertexArray(array);
		for(buffer in buffers)if(deletedBuffers.indexOf(buffer)<0)GL.deleteBuffer(buffer);
		for(program in programs)if(deletedPrograms.indexOf(program)<0)GL.deleteProgram(program);
	}
}

#if (cpp && lime_cffi && !macro)
@:access(lime._internal.backend.native.NativeOpenGLRenderContext)
private class RetainedFaultNativeContext extends lime._internal.backend.native.NativeOpenGLRenderContext
{
	var fault:RetainedAllocationFaults;
	public function new(fault:RetainedAllocationFaults) { super(); this.fault=fault; }
	override public function createBuffer():GLBuffer {
		if(fault.fail("createBuffer"))return null;
		var value=super.createBuffer();if(value!=null)fault.buffers.push(value);return value;
	}
	override public function deleteBuffer(buffer:GLBuffer):Void {if(buffer!=null)fault.deletedBuffers.push(buffer);super.deleteBuffer(buffer);}
	override public function bindBuffer(target:Int,buffer:GLBuffer):Void {fault.fail("bindBuffer");super.bindBuffer(target,buffer);}
	override public function bufferData(target:Int,size:Int,data:lime.utils.DataPointer,usage:Int):Void {fault.fail("bufferData");super.bufferData(target,size,data,usage);}
	override public function bufferSubData(target:Int,offset:Int,size:Int,data:lime.utils.DataPointer):Void {fault.fail("bufferSubData");super.bufferSubData(target,offset,size,data);}
	override public function createProgram():GLProgram {
		if(fault.fail("createProgram"))return null;
		var value=super.createProgram();if(fault.trackPrograms && value!=null)fault.programs.push(value);return value;
	}
	override public function deleteProgram(program:GLProgram):Void {if(fault.trackPrograms && program!=null)fault.deletedPrograms.push(program);super.deleteProgram(program);}
	override public function getUniformLocation(program:GLProgram,name:String):GLUniformLocation {fault.fail("getUniformLocation");return super.getUniformLocation(program,name);}
	override public function getAttribLocation(program:GLProgram,name:String):Int {fault.fail("getAttribLocation");return super.getAttribLocation(program,name);}
	override public function drawElements(mode:Int,count:Int,type:Int,offset:lime.utils.DataPointer):Void {fault.fail("drawElements");super.drawElements(mode,count,type,offset);}
	override public function drawArrays(mode:Int,first:Int,count:Int):Void {fault.fail("drawArrays");super.drawArrays(mode,first,count);}
	override public function createVertexArray():GLVertexArrayObject {
		if(fault.fail("createVertexArray"))return null;
		var value=super.createVertexArray();if(value!=null)fault.arrays.push(value);return value;
	}
	override public function deleteVertexArray(array:GLVertexArrayObject):Void {if(array!=null)fault.deletedArrays.push(array);super.deleteVertexArray(array);}
	override public function bindVertexArray(array:GLVertexArrayObject):Void {fault.fail("bindVertexArray");super.bindVertexArray(array);}
	override public function vertexAttribPointer(index:Int,size:Int,type:Int,normalized:Bool,stride:Int,offset:lime.utils.DataPointer):Void {
		fault.fail("vertexAttribPointer");super.vertexAttribPointer(index,size,type,normalized,stride,offset);
	}
	override public function enableVertexAttribArray(index:Int):Void {fault.fail("enableVertexAttribArray");super.enableVertexAttribArray(index);}
	override public function vertexAttribDivisor(index:Int,divisor:Int):Void {fault.fail("vertexAttribDivisor");super.vertexAttribDivisor(index,divisor);}
	override public function drawArraysInstanced(mode:Int,first:Int,count:Int,instanceCount:Int):Void {
		fault.fail("drawArraysInstanced");super.drawArraysInstanced(mode,first,count,instanceCount);
	}
}
#end
