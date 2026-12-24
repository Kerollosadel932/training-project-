import { createWebHandler, loadConfig } from '../server.mjs';

const handler = createWebHandler(loadConfig(), {}, '/describe');

export default {
  fetch(request) {
    return handler(request);
  },
};
