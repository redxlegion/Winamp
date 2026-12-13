/*
  A drop that comes from the pasteboard.

  The tests use it to let the view of a window do a drop, the same way as
  the window server does it.  Only the pasteboard is needed, the rest of
  the drag does not happen in the tests.
*/

#ifndef NULLSOFT_WINAMP_TEST_MOCKDRAG_H
#define NULLSOFT_WINAMP_TEST_MOCKDRAG_H

#import <AppKit/AppKit.h>

@interface MockDrag : NSObject <NSDraggingInfo>
{
  NSPasteboard *_pasteboard;
  NSPoint _location;
}

- (void)setPasteboard:(NSPasteboard *)pasteboard;
/* the place of the drop, on the screen */
- (void)setLocation:(NSPoint)location;
@end

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wobjc-protocol-property-synthesis"
@implementation MockDrag

- (void)setPasteboard:(NSPasteboard *)pasteboard
{
  _pasteboard = pasteboard;
}

- (void)setLocation:(NSPoint)location
{
  _location = location;
}

- (NSPasteboard *)draggingPasteboard { return _pasteboard; }
- (NSDragOperation)draggingOperation { return NSDragOperationCopy; }
- (NSDragOperation)draggingOperationForContext:(void *)context { return NSDragOperationCopy; }
- (NSPoint)draggingLocation { return _location; }
- (NSPoint)draggingLocationForContext:(void *)context { return _location; }
- (BOOL)draggingSourceOperationMaskForContext:(void *)context { return YES; }
- (NSArray<NSString *> *)draggingPasteboardTypes { return @[ NSPasteboardTypeFileURL ]; }
- (id)draggingSource { return nil; }
- (NSDragOperation)draggingSourceOperationMask { return NSDragOperationCopy; }
- (void)draggingEnded:(NSDragOperation)operation { }
- (void)enumerateDraggingItemsForView:(NSView *)view
                               mask:(NSDragOperation)mask
                            usingBlock:(void (^)(NSDraggingItem *, NSInteger, BOOL *))block { }
- (NSArray<NSDraggingItem *> *)draggingItems { return @[]; }

/* the parts of the drag that the test does not need */
- (NSImage *)draggedImage { return nil; }
- (NSPoint)draggedImageLocation { return NSMakePoint(0, 0); }
- (BOOL)animatesToDestination { return NO; }
- (NSDraggingFormation)draggingFormation { return NSDraggingFormationNone; }
- (NSInteger)draggingSequenceNumber { return 0; }
- (NSInteger)numberOfValidItemsForDrop { return 1; }
- (NSSpringLoadingHighlight)springLoadingHighlight { return NSSpringLoadingHighlightNone; }
- (NSWindow *)draggingDestinationWindow { return nil; }
- (void)resetSpringLoading { }
- (void)slideDraggedImageTo:(NSPoint)screenPoint { }
- (void)enumerateDraggingItemsWithOptions:(NSDraggingItemEnumerationOptions)options
                                  forView:(NSView *)view
                                  classes:(NSArray *)classes
                             searchOptions:(NSDictionary *)searchOptions
                               usingBlock:(void (^)(NSDraggingItem *, NSInteger, BOOL *))block { }

@end
#pragma clang diagnostic pop

#endif
