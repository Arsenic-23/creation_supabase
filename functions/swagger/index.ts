
import { corsHeaders } from '../_shared/cors.ts';
import spec from './openapi.json' assert { type: "json" };

console.log("Serving Swagger UI");

Deno.serve(async (req) => {
  // Handle CORS
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  const url = new URL(req.url);

  // Serve the JSON spec
  if (url.pathname.endsWith('/spec')) {
     return new Response(JSON.stringify(spec), {
       headers: { ...corsHeaders, 'Content-Type': 'application/json' },
     });
  }

  // Serve the UI (Basic Swagger HTML)
  const html = `
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="UTF-8">
      <title>StudioX API Docs</title>
      <link rel="stylesheet" type="text/css" href="https://unpkg.com/swagger-ui-dist@5/swagger-ui.css" />
      <style> body { margin: 0; padding: 0; } </style>
    </head>
    <body>
      <div id="swagger-ui"></div>
      <script src="https://unpkg.com/swagger-ui-dist@5/swagger-ui-bundle.js" charset="UTF-8"> </script>
      <script>
        window.onload = () => {
          window.ui = SwaggerUIBundle({
            spec: ${JSON.stringify(spec)},
            dom_id: '#swagger-ui',
            presets: [
              SwaggerUIBundle.presets.apis,
              SwaggerUIBundle.SwaggerUIStandalonePreset
            ],
            layout: "BaseLayout",
          });
        };
      </script>
    </body>
    </html>
  `;

  return new Response(html, {
    headers: { ...corsHeaders, 'Content-Type': 'text/html' },
  });
});
