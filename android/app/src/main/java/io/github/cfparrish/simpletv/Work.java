package io.github.cfparrish.simpletv;

/** A unit of work whose result answers one method-channel call. */
interface Work {
    Object run() throws Exception;
}
