CREATE TABLE products (id serial PRIMARY KEY, name text NOT NULL);
INSERT INTO products (name) VALUES ('Coffee'), ('Tea');

-- Requests without a login run as this role. It can only read.
CREATE ROLE visitor NOLOGIN;
GRANT SELECT ON products TO visitor;
GRANT visitor TO api;
