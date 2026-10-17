package cases.build;

import gx.tools.build.internal.ProjectCoercion;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for ProjectCoercion.field() with a fallback.
 *
 * The fallback overload used to return the raw reflected value when the field
 * was present, so an explicit JSON null (present-but-null) returned null instead
 * of the fallback, corrupting bool/int spec fields. The fix treats an explicit
 * null the same as a missing field.
 */
@:access(gx.tools.build.internal.ProjectCoercion)
class ProjectCoercionFieldTest extends Test
{
	public function testFieldFallsBackOnExplicitNull():Void
	{
		var obj = {present: 5, nul: null};

		Assert.equals(42, ProjectCoercion.field(obj, "nul", 42)); // explicit null -> fallback
		Assert.equals(5, ProjectCoercion.field(obj, "present", 42)); // present -> value
		Assert.equals(42, ProjectCoercion.field(obj, "missing", 42)); // missing -> fallback
	}

	public function testTextureCookingOptionsSurviveProjectCoercion():Void
	{
		var project = ProjectCoercion.fromDynamic({assets: [{source: "assets", texturePack: {cook: true, mipmaps: true}}]});
		Assert.isTrue(project.assets[0].texturePack.cook);
		Assert.isTrue(project.assets[0].texturePack.mipmaps);
		var defaults = ProjectCoercion.fromDynamic({assets: [{source: "assets", texturePack: {cook: null, mipmaps: null}}]});
		Assert.isFalse(defaults.assets[0].texturePack.cook);
		Assert.isFalse(defaults.assets[0].texturePack.mipmaps);
	}
}
