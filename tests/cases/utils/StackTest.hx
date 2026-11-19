package cases.utils;

import gx.utils.Stack;
import utest.Assert;
import utest.Test;

class StackTest extends Test
{
	public function testLastInFirstOutAndEmptyGivesNull():Void
	{
		var stack = new Stack<String>();
		Assert.isTrue(stack.isEmpty);
		stack.push("a");
		stack.push("b");
		Assert.equals(2, stack.length);
		Assert.equals("b", stack.pop());
		Assert.equals("a", stack.pop());
		Assert.isNull(stack.pop());
		Assert.equals(0, stack.length);
	}

	public function testEmptyingAndRefillingKeepsOrder():Void
	{
		var stack = new Stack<Int>();
		for (round in 0...3)
		{
			for (i in 0...100) stack.push(i);
			for (i in 0...100) Assert.equals(99 - i, stack.pop());
		}
		stack.push(7);
		stack.clear();
		Assert.isTrue(stack.isEmpty);
	}
}
