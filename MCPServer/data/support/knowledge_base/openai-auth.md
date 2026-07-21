# OpenAI provider authorization

## API key is entered for the current session

AIAdvent sends an OpenAI API key only with the request that the user starts. The application does not store the key in the project repository or restore it after a restart. Enter the key again in the **API key** field before sending a request.

## Provider returns HTTP 401

HTTP 401 means the provider did not accept the submitted credential. Check that the key belongs to the intended OpenAI account and has not been revoked. Do not paste a key into a chat message, ticket, log, or screenshot.

## What support can confirm

Support can confirm whether the application sent an empty key or whether the provider returned a status code. Support cannot view or recover the key value.
