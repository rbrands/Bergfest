import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';

const url = process.env.SWA_URL;
if (!url) {
  throw new Error('SWA_URL is required.');
}

const baseUrl = new URL(url);
if (baseUrl.protocol !== 'https:' || baseUrl.username || baseUrl.password) {
  throw new Error('SWA_URL must be an HTTPS URL without credentials.');
}

async function check(path, validate) {
  let lastError;
  for (let attempt = 1; attempt <= 6; attempt++) {
    try {
      const response = await fetch(new URL(path, baseUrl), {
        headers: { Accept: 'application/json' },
        redirect: 'manual',
        signal: AbortSignal.timeout(15000)
      });
      await validate(response);
      console.log(`${path}: OK`);
      return;
    } catch (error) {
      lastError = error;
      if (attempt < 6) {
        await delay(5000);
      }
    }
  }
  throw new Error(`${path}: ${lastError.message}`);
}

function expectResponse(response, status, contentType) {
  if (response.status !== status) {
    throw new Error(`expected HTTP ${status}, received ${response.status}`);
  }
  if (!response.headers.get('content-type')?.toLowerCase().startsWith(contentType)) {
    throw new Error(`expected content type ${contentType}`);
  }
}

function expectJavaScript(response) {
  const contentType = response.headers.get('content-type')?.toLowerCase() ?? '';
  if (response.status !== 200 || !/^(text|application)\/javascript(?:;|$)/.test(contentType)) {
    throw new Error(`expected HTTP 200 JavaScript, received HTTP ${response.status} ${contentType}`);
  }
}

await check('/', async response => {
  expectResponse(response, 200, 'text/html');
  const html = await response.text();
  if (!html.includes('_framework/blazor.webassembly.js') || !html.includes('Client.styles.css')) {
    throw new Error('Blazor bootstrap or stylesheet reference is missing');
  }
  if (html.includes('_content/Blazored.Modal/blazored-modal.css') ||
      html.includes('_content/Blazored.Modal/blazored.modal.js')) {
    throw new Error('obsolete Blazored.Modal asset references remain');
  }
});

await check('/_framework/blazor.webassembly.js', async response => {
  expectJavaScript(response);
});

await check('/Client.styles.css', async response => {
  expectResponse(response, 200, 'text/css');
  if (!(await response.text()).includes('Blazored.Modal.bundle.scp.css')) {
    throw new Error('Blazored.Modal styles are not included');
  }
});

await check('/_content/Blazored.Modal/Blazored.Modal.bundle.scp.css', async response => {
  expectResponse(response, 200, 'text/css');
});

await check('/_content/Blazored.Modal/BlazoredModal.razor.js', async response => {
  expectJavaScript(response);
});

await check('/api/GetVersion', async response => {
  expectResponse(response, 200, 'application/json');
  const body = await response.json();
  if (typeof body !== 'string' || !body.trim()) {
    throw new Error('version response is not a nonempty JSON string');
  }
});

await check('/api/GetSegment/0', async response => {
  expectResponse(response, 400, 'application/json');
  const body = await response.json();
  if (body.Message !== 'Missing segmentId for call GetSegment()') {
    throw new Error('unexpected JSON validation error');
  }
});

const articleKey = `deployment-smoke-${randomUUID()}`;
await check(`/api/GetArticle/${articleKey}`, async response => {
  expectResponse(response, 200, 'application/json');
  const body = await response.json();
  if (body.articleKey !== articleKey) {
    throw new Error('unexpected article JSON or route parameter');
  }
});

await check('/api/GetUsers', async response => {
  if (response.status !== 401 && response.status !== 403) {
    throw new Error(`expected an authorization denial, received HTTP ${response.status}`);
  }
});
