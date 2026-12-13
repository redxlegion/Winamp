#pragma once

#include "foundation/types.h"
#include "nu/queue_node.h"

#include <stdlib.h> /* posix_memalign/free, used by the generic implementation */

/* lock free stack object
multiple threads can push and pop without locking
note that order is not guaranteed.  that is, if Thread 1 calls Insert before Thread 2, Thread 2's item might still make it in before.

the implementation lives in the generic (portable) nu/LockFreeLIFO.c - this
header only provides the types and the declarations.
*/

#ifdef __cplusplus
extern "C" {
#endif

	typedef struct lifo_struct_t
	{
		queue_node_t * volatile head;
	} lifo_t;

	/* use this to allocate an object that will go into this */
	queue_node_t *lifo_malloc(size_t bytes);
	void lifo_free(queue_node_t *ptr);

	void lifo_init(lifo_t *lifo);
	void lifo_push(lifo_t *lifo, queue_node_t *cl);
	queue_node_t *lifo_pop(lifo_t *lifo);

#ifdef __cplusplus
}
#endif
