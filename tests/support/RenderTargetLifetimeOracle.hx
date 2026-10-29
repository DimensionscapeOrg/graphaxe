package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;

/** Real framebuffer lifetimes across disposal, nested scopes and context teardown. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.rendering.RenderTarget)
class RenderTargetLifetimeOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks = 0, errors:Array<String> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 30) errors.push(label); }
		var textures:Array<RenderTexture> = [], quad = new Quad(16, 16, 0x55AA33);
		context.getMaxBatchTextureSlots();
		try
		{
			for (samples in [1, 2]) for (scope in ["parent", "current", "managed"])
			{
				if (samples > 1 && context.resolveRequestedRenderTargetSamples(2) < 2) continue;
				var label = scope + "/" + samples;
				var parent = new RenderTexture(null, 16, 16, true, true, 1, samples); textures.push(parent);
				var child = new RenderTexture(null, 16, 16, true, true, 1, samples); textures.push(child);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x2244CC, 1, true, parent.renderTarget);
				context.pushClipRect(new Rectangle(2, 2, 10, 10));
				if (scope != "managed") context.pushRenderTarget(child.renderTarget, new Viewport(0, 0, 16, 16), 0x663399, 1, true);
				else context.beginManagedDraw();
				var disposed = scope == "current" ? child : parent, target = disposed.renderTarget, data = disposed.data;
				var handle = context.renderTargetHandles.get(target), bytes = context.getTextureMemoryStats().totalBytes;
				disposed.dispose();
				check(data.disposed && disposed.data == null && target.__nativeHandle == null && !context.renderTargetHandles.exists(target), label + ": logical disposal is immediate");
				check(GL.isFramebuffer(handle.framebuffer), label + ": referenced framebuffer remains live");
				if (handle.resolveFramebuffer != null) check(GL.isFramebuffer(handle.resolveFramebuffer), label + ": referenced resolve framebuffer remains live");
				check(context.getTextureMemoryStats().totalBytes == bytes, label + ": deferred native storage remains accounted");
				check(context.retiredRenderTargetHandles.length == 1, label + ": referenced target is queued once");
				// Repeated disposal cannot retire a scope-owned handle a second time.
				disposed.dispose();
				if (scope == "managed") {
					GL.bindFramebuffer(GL.FRAMEBUFFER, null); context.endManagedDraw();
					check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == handle.framebuffer && context.currentRenderTargetHandle == handle, label + ": managed snapshot restores live target");
				} else {
					context.popRenderTarget();
					if (scope == "parent") check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == handle.framebuffer && context.currentRenderTargetHandle == handle, label + ": parent snapshot restores live target");
					else check(!GL.isFramebuffer(handle.framebuffer), label + ": current target retires when popped");
				}
				check(GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth == 10, label + ": original parent clip restored");
				context.drawFastQuadMesh(quad, new Matrix(), 1); context.endFrame();
				check(!GL.isFramebuffer(handle.framebuffer), label + ": final scope retires native framebuffer");
				if (handle.resolveFramebuffer != null) check(!GL.isFramebuffer(handle.resolveFramebuffer), label + ": final scope retires resolve framebuffer");
				check(!GL.isTexture(cast handle.textureHandle.native), label + ": final scope retires target texture");
				check(context.getTextureMemoryStats().totalBytes < bytes, label + ": retired storage leaves accounting");
				check(context.retiredRenderTargetHandles.length == 0, label + ": completed scopes leave no pending retirement");
				var survivor = scope == "parent" ? child : scope == "current" ? parent : null;
				if (survivor != null) {
					var pixels = context.captureRenderTarget(survivor.renderTarget);
					check(scope == "parent" ? pixels.getPixel32(4, 4) == 0xFF663399 : pixels.getPixel32(4, 4) == 0xFF55AA33 && pixels.getPixel32(0, 0) == 0xFF2244CC,
						label + ": surviving target pixels are not redirected/corrupted"); pixels.dispose();
				}
				check(GL.getError() == GL.NO_ERROR, label + ": disposal and scope restoration leave no GL error");
				var rejected = false;
				try context.captureRenderTarget(target) catch (_:gx.errors.StateError) rejected = true;
				check(rejected && !context.renderTargetHandles.exists(target) && target.__nativeHandle == null, label + ": disposed target metadata cannot resurrect storage");
				check(!context.isFrameActive() && context.frameStateStack.length == 0, label + ": rejected resurrection leaves no scope");
				if (survivor != null) survivor.dispose();
				while (GL.getError() != GL.NO_ERROR) {}
			}
			// Eviction can replace a live texture's context handle before the old scope ends.
			var replacement = new RenderTexture(null, 16, 16, true, true, 1); textures.push(replacement);
			context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x2244CC, 1, true, replacement.renderTarget);
			var oldHandle = context.currentRenderTargetHandle;
			context.releaseTextureData(replacement.data); context.prepareTexture(replacement);
			var newHandle = context.renderTargetHandles.get(replacement.renderTarget);
			check(oldHandle != newHandle && GL.isFramebuffer(oldHandle.framebuffer) && GL.isFramebuffer(newHandle.framebuffer), "replacement coexists with the old scope-owned handle");
			context.endFrame();
			check(!GL.isFramebuffer(oldHandle.framebuffer) && GL.isFramebuffer(newHandle.framebuffer), "old retirement leaves replacement native storage intact");
			check(context.renderTargetHandles.get(replacement.renderTarget) == newHandle && replacement.renderTarget.__nativeHandle == newHandle,
				"old retirement leaves replacement registration intact");
			context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0xAA7733, 1, true, replacement.renderTarget); context.endFrame();
			var pixels = context.captureRenderTarget(replacement.renderTarget);
			check(pixels.getPixel32(4, 4) == 0xFFAA7733, "replacement renders after old retirement"); pixels.dispose(); replacement.dispose();
			check(GL.getError() == GL.NO_ERROR, "replacement retirement leaves no GL error");

			// The same RenderTarget metadata can have distinct per-context native handles.
			var shared = new RenderTexture(null, 16, 16, true, true, 1); textures.push(shared);
			context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x2244CC, 1, true, shared.renderTarget);
			context.beginManagedDraw(); var firstHandle = context.currentRenderTargetHandle;
			var other = new GLRenderContext(); other.prepareTexture(shared);
			var secondHandle = other.renderTargetHandles.get(shared.renderTarget);
			shared.dispose();
			check(firstHandle != secondHandle && GL.isFramebuffer(firstHandle.framebuffer) && !GL.isFramebuffer(secondHandle.framebuffer),
				"shared logical disposal defers only the scope-owned context handle");
			check(other.getTextureMemoryStats().totalBytes == 0, "inactive context releases its own accounting immediately");
			other.dispose(); context.endManagedDraw(); context.endFrame();
			check(!GL.isFramebuffer(firstHandle.framebuffer) && context.retiredRenderTargetHandles.length == 0, "shared active handle retires after its final scope");
			check(GL.getError() == GL.NO_ERROR, "shared-context retirement leaves no GL error");
			for (teardown in ["invalidate", "dispose"])
			{
				var target = new RenderTexture(null, 16, 16, true, true, 1, 2); textures.push(target);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0x2244CC, 1, true, target.renderTarget);
				context.beginManagedDraw(); var handle = context.currentRenderTargetHandle;
				target.dispose();
				if (teardown == "invalidate") context.invalidate(); else { context.dispose(); context.dispose(); }
				check(!GL.isFramebuffer(handle.framebuffer) && !GL.isTexture(cast handle.textureHandle.native), teardown + ": teardown drains deferred native resources");
				check(!context.isFrameActive() && context.managedDrawDepth == 0 && context.frameStateStack.length == 0, teardown + ": teardown clears scope owners");
				check(context.getTextureMemoryStats().totalBytes == 0, teardown + ": teardown clears resident accounting");
				check(context.retiredRenderTargetHandles.length == 0, teardown + ": teardown clears pending retirements");
				check(GL.getError() == GL.NO_ERROR, teardown + ": teardown leaves no GL error");
				var fresh = new RenderTexture(null, 16, 16, true, true, 1); textures.push(fresh);
				context.beginFrame(new Viewport(0, 0, 16, 16), new Matrix(), 0xAA7733, 1, true, fresh.renderTarget); context.endFrame();
				var pixels = context.captureRenderTarget(fresh.renderTarget);
				check(pixels.getPixel32(4, 4) == 0xFFAA7733, teardown + ": later context initialization renders normally"); pixels.dispose(); fresh.dispose();
			}
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		if (context.managedDrawDepth > 0) context.endManagedDraw(); context.endFrame();
		for (texture in textures) texture.dispose(); quad.dispose();
		return {success:errors.length == 0, assertions:checks, errors:errors};
	}
}
