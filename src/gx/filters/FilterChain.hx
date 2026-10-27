package gx.filters;

import gx.events.Event;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;

/**
 * Filter that applies multiple fragment filters in sequence.
 */
class FilterChain extends FragmentFilter
{
	private var filters:Array<FragmentFilter>;

	/**
	 * Creates a filter chain.
	 *
	 * @param items Optional initial filter list.
	 */
	public function new(?items:Array<FragmentFilter>)
	{
		super();
		filters = [];

		if (items != null)
		{
			for (filter in items)
			{
				if (filter != null) addFilter(filter);
			}
		}
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		for (filter in filters)
		{
			filter.removeEventListener(Event.CHANGE, onSubFilterChanged);
			filter.dispose();
		}

		filters.resize(0);
		super.dispose();
	}

	/** @inheritDoc */
	public override function getShaderVariants():Array<gx.rendering.UiShaderVariant>
	{
		var result:Array<gx.rendering.UiShaderVariant> = [];
		for (filter in filters) result = result.concat(filter.getShaderVariants());
		// Empty chains do no processing, but can use the base direct-pass path.
		return filters.length == 0 ? super.getShaderVariants() : result;
	}

	/** @inheritDoc */
	public override function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		if (filters.length == 0)
		{
			return input;
		}

		var current = input;
		var previousOwner:FragmentFilter = null;

		for (filter in filters)
		{
			var next = filter.process(context, runtime, current, width, height);

			// A filter can hand back its input unchanged (a zero blur, for one). That texture still belongs to the
			// filter that made it and is still the input of the next filter, so it must not be released yet.
			if (next == current) continue;

			if (previousOwner != null && current != input)
			{
				previousOwner.releaseCacheTexture(current);
			}

			current = next;
			previousOwner = filter;
		}

		return current;
	}

	/** @inheritDoc */
	public override function getDirectPass(runtime:GraphaxeRuntime, width:Int, height:Int):FragmentFilter
	{
		if (filters.length == 0)
		{
			return super.getDirectPass(runtime, width, height);
		}

		if (filters.length == 1)
		{
			return filters[0].getDirectPass(runtime, width, height);
		}

		return null;
	}

	/** @inheritDoc */
	public override function releaseCacheTexture(?texture:Texture):Void
	{
		super.releaseCacheTexture(texture);
		for (filter in filters)
		{
			filter.releaseCacheTexture(texture);
		}
	}

	/** @inheritDoc */
	public override function getPaddingLeft():Float
	{
		var padding = 0.0;
		for (filter in filters) if (filter.getPaddingLeft() > padding) padding = filter.getPaddingLeft();
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingLeftForScale(scaleFactor:Float):Float
	{
		var padding = 0.0;
		for (filter in filters) if (filter.getPaddingLeftForScale(scaleFactor) > padding) padding = filter.getPaddingLeftForScale(scaleFactor);
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingRight():Float
	{
		var padding = 0.0;
		for (filter in filters) if (filter.getPaddingRight() > padding) padding = filter.getPaddingRight();
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingRightForScale(scaleFactor:Float):Float
	{
		var padding = 0.0;
		for (filter in filters) if (filter.getPaddingRightForScale(scaleFactor) > padding) padding = filter.getPaddingRightForScale(scaleFactor);
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingTop():Float
	{
		var padding = 0.0;
		for (filter in filters) if (filter.getPaddingTop() > padding) padding = filter.getPaddingTop();
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingTopForScale(scaleFactor:Float):Float
	{
		var padding = 0.0;
		for (filter in filters) if (filter.getPaddingTopForScale(scaleFactor) > padding) padding = filter.getPaddingTopForScale(scaleFactor);
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingBottom():Float
	{
		var padding = 0.0;
		for (filter in filters) if (filter.getPaddingBottom() > padding) padding = filter.getPaddingBottom();
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingBottomForScale(scaleFactor:Float):Float
	{
		var padding = 0.0;
		for (filter in filters) if (filter.getPaddingBottomForScale(scaleFactor) > padding) padding = filter.getPaddingBottomForScale(scaleFactor);
		return padding;
	}

	/** Appends a filter to the end of the chain. */
	public function addFilter(filter:FragmentFilter):Void
	{
		addFilterAt(filter, filters.length);
	}

	/** Inserts a filter at a specific index. */
	public function addFilterAt(filter:FragmentFilter, index:Int):Void
	{
		if (filter == null) return;

		if (index < 0) index = 0;
		if (index > filters.length) index = filters.length;
		filters.insert(index, filter);
		filter.addEventListener(Event.CHANGE, onSubFilterChanged);
		setRequiresRedraw();
	}

	/** Returns the filter at the given index. */
	public function getFilterAt(index:Int):FragmentFilter
	{
		if (index < 0) index += filters.length;
		return filters[index];
	}

	/** Returns the index of a filter in the chain, or `-1` when absent. */
	public function getFilterIndex(filter:FragmentFilter):Int
	{
		return filters.indexOf(filter);
	}

	/** Removes a filter from the chain. */
	public function removeFilter(filter:FragmentFilter, dispose:Bool = false):FragmentFilter
	{
		var index = getFilterIndex(filter);
		return index >= 0 ? removeFilterAt(index, dispose) : filter;
	}

	/** Removes the filter at a specific index. */
	public function removeFilterAt(index:Int, dispose:Bool = false):FragmentFilter
	{
		if (index < 0 || index >= filters.length) return null;
		var filter = filters[index];
		var lastIndex = filters.length - 1;
		while (index < lastIndex)
		{
			filters[index] = filters[index + 1];
			index++;
		}
		filters.resize(lastIndex);

		if (filter != null)
		{
			filter.removeEventListener(Event.CHANGE, onSubFilterChanged);
			if (dispose) filter.dispose();
			setRequiresRedraw();
		}
		return filter;
	}

	/** Number of filters in the chain. */
	public var numFilters(get, never):Int;

	private function get_numFilters():Int
	{
		return filters.length;
	}

	private function onSubFilterChanged(event:Event):Void
	{
		setRequiresRedraw();
	}
}
