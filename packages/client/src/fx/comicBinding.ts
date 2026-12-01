import { registerCutIn, registerDealer } from './bridge.js';
import { cutIn, dealer } from './comic/index.js';

// Plug the 2D comic character layer into the director's late-bound handles.
registerCutIn(cutIn);
registerDealer(dealer);

export { DealerStage } from './comic/index.js';
