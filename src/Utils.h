#import <Foundation/Foundation.h>

void dispatch_once_on_main_thread(dispatch_once_t *predicate,
                                  dispatch_block_t block);
void frame_run_on_main(dispatch_block_t block);
