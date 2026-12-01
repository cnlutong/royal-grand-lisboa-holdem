import { registerCutIn, registerDealer } from './bridge.js';
import { cutIn, dealer } from './heroes/index.js';

// Plug the 3D character layer into the director's late-bound handles.
registerCutIn(cutIn);
registerDealer(dealer);

export { DealerStage } from './heroes/index.js';
