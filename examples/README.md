# Examples

Each example is a setup that you can run and then change for your own application. The passwords in them are
placeholders. The commands start in the root of the repository.

## WordPress with MariaDB

MariaDB takes a while to set up its database on the first start, and WordPress shows an error page until then.
dockerize:

- waits until the database accepts the user and password of WordPress, not only until its port is open,
- writes the PHP settings, such as the upload limit, from environment variables, and
- shows WordPress's own log file in the output of the container.

```sh
cd examples/wordpress
docker compose up --build
```

Then open <http://localhost:8080>. `docker compose down --volumes` removes the containers and all data.

## nginx as a load balancer

One nginx in front of several applications, each with its own host name and any number of servers. The list is
JSON in one environment variable, and the template loops over it. The templates of the nginx image itself can
only replace variables.

```sh
cd examples/load-balancer
docker compose up --build
```

Then open <http://shop.localhost:8080> several times: `shop-1` and `shop-2` take turns.
<http://blog.localhost:8080> is the other application. To add a server, change `APPS` in `compose.yaml`.

## Kubernetes: migrate the database before the application starts

Kubernetes has no setting for "start this after the database". Here, an init container with the dockerize image
waits for PostgreSQL, a second one changes the database schema, and only then the application starts. Nothing has
to be built. Everything goes into a namespace of its own, `dockerize-example`, in the cluster that
`kubectl config current-context` shows. Use a cluster for testing: the passwords are public, and by default every pod
in the cluster reaches the database.

```sh
kubectl apply -k examples/kubernetes
kubectl -n dockerize-example rollout status deployment/api
kubectl -n dockerize-example port-forward service/api 3000
```

Then open <http://localhost:3000/products>. This shows the waiting:

```sh
kubectl -n dockerize-example logs deployment/api -c wait-for-database
```

To change the schema, add a file such as `2_prices.up.sql` to `migrations`, name it in `kustomization.yaml` and run
the first command again. The new file gives the ConfigMap a new name, so that Kubernetes starts new pods, which run
the migration. This removes the namespace with everything in it:

```sh
kubectl delete -k examples/kubernetes
```
