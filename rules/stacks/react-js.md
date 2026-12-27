## React and JavaScript frontend rules

- This is JavaScript, not TypeScript. Do not add `.ts` or `.tsx` files. Describe shared shapes with JSDoc.
- Call the BFF only, never the API directly, and only through the existing client module.
- Use function components and hooks. Keep data fetching out of presentational components.
- Handle loading, error and empty states for anything fetched.
- Treat a newly added field as possibly missing, because the BFF may deploy later than the UI.
- Use semantic HTML and label every form control.
- Test what the user sees, by role or text, not component internals.
