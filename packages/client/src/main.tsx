import '@fontsource/dela-gothic-one/400.css';
import '@fontsource/zcool-qingke-huangyou/400.css';
import '@fontsource/anton/400.css';
import '@fontsource/ma-shan-zheng/400.css';
import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { App } from './App.js';
import { fx3d } from './fx/fx3d.js';
import { manga } from './fx/manga/bus.js';
import './styles/index.css';

if (import.meta.env.DEV) {
  // Dev-only handle for triggering effects from the console
  (window as unknown as { __fx: unknown }).__fx = { manga, fx3d };
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <App />
  </StrictMode>,
);
