package cases.filters;

import gx.rendering.macros.VulkanFilterFragment;
import support.VulkanFilterShaders;
import utest.Assert;
import utest.Test;

/** The programs that the library's filters are drawn with on Vulkan are of the shaders as they are. If not, `support.VulkanFilterShaders` makes them again. */
class VulkanProgramsTest extends Test {
	public function testTheyAreUpToDate():Void {
		var sources = VulkanFilterShaders.sources();
		check(sources["backdrop_composite"], VulkanFilterShaders.committed("backdrop_composite"));
		check(sources["backdrop_present"], VulkanFilterShaders.committed("backdrop_present"));
		check(sources["bloom_bright"], VulkanFilterShaders.committed("bloom_bright"));
		check(sources["bloom_composite"], VulkanFilterShaders.committed("bloom_composite"));
		check(sources["color_grade"], VulkanFilterShaders.committed("color_grade"));
	}

	static function check(source:String, committed:String, ?pos:haxe.PosInfos):Void {
		var made = new VulkanFilterFragment(source);
		Assert.isNull(made.problem, pos);
		Assert.equals(committed, made.source, pos);
	}
}
