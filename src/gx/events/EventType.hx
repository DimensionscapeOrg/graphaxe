package gx.events;

/**
 * The name of an event, typed by the event it names: Emitter's `EventType`. A listener added for an
 * `EventType<T>` takes a `T`, checked when it is compiled; at run time it is the `String`.
 */
typedef EventType<T:emitter.Event> = emitter.EventType<T>;
