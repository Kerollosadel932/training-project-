import { createWebHandler, loadConfig } from '../server.mjs';

const handler = createWebHandler(loadConfig(), {}, '/healthz');

export default {
  fetch(request) {
    return handler(request);
  },
};
