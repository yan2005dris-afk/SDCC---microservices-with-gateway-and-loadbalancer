# Guion del video de demostración (máx. 5 min)

## Preparación (antes de grabar)

1. Levantar el sistema limpio (así el stock inicial coincide con el guion):
   ```bash
   docker compose down -v
   docker compose up -d
   docker compose ps        # esperar a que todo esté "healthy"
   ```
2. Tener abiertos: navegador con Eureka, Thunder Client y una terminal con letra grande.
3. Después de cada envío, revisar **tres cosas**: el código de estado, el cuerpo (Response) y la pestaña **Headers**. Los headers `X-Instance-Id` y `X-Database-Node` son la evidencia principal del video.


### Headers que vamos a interpretar

| Header | Qué significa |
|---|---|
| `X-Instance-Id` | Instancia de order-service que atendió la petición (`order-service-1:8081` o `order-service-2:8083`). |
| `X-Database-Node` | Nodo PostgreSQL que resolvió la operación: `PRIMARY`, `REPLICA_1` o `REPLICA_2`. |
| `X-Replication-Lag-Ms` | Retraso de la réplica respecto del primario, en milisegundos. Solo aparece cuando se lee de una réplica. |

---

## 1. Yandris: Arquitectura y registro en Eureka (0:00 – 0:50)

> "Buenas. Vamos a demostrar un sistema de microservicios construido con Spring Cloud.
> Hay dos servicios de negocio. **order-service** recibe y guarda los pedidos, y corre en dos instancias. **inventory-service** administra los productos, su stock y su precio.
> Alrededor de ellos hay tres piezas de infraestructura. **Eureka** es el directorio donde cada servicio se registra al arrancar, para que los demás lo encuentren por nombre y no por IP. El **API Gateway**, en el puerto 8080, es la única entrada al sistema: recibe todas las peticiones y las reenvía a una instancia disponible. Y **PostgreSQL** tiene un primario, que recibe todas las escrituras, y dos réplicas que copian sus datos en tiempo real y atienden lecturas."

**Acción:** Mostrar panel de eureka `http://localhost:8761`

> "Este es el panel de Eureka. En la sección *Instances currently registered* vemos tres aplicaciones: API-GATEWAY, INVENTORY-SERVICE y ORDER-SERVICE. ORDER-SERVICE muestra **dos** instancias, `order-service-1:8081` y `order-service-2:8083`, ambas en estado UP. Eso significa que el gateway tiene dos destinos posibles para cada pedido."

---

## 2. Gino: Disponibilidad por el gateway y balanceo (0:50 – 1:40)

**Petición 1: el gateway está vivo**

- **GET** `http://localhost:8080/actuator/health`
- **Resultado esperado:** `200 OK` con `{"status":"UP"}`

> "Primero comprobamos el gateway. El 200 con estado UP indica que está en línea y listo para enrutar."

**Petición 2: acceso a inventario a través del gateway**

- **GET** `http://localhost:8080/api/inventory/PROD-001`
- **Resultado esperado:** `200 OK`
  ```json
  { "productCode": "PROD-001", "name": "Laptop Dell XPS 15", "stock": 50, "reservedStock": 0, "unitPrice": 1899.99, ... }
  ```

> "Pedimos un producto al puerto 8080, que es el gateway, no al 8082 del servicio. Que llegue la respuesta demuestra que el gateway buscó a inventory-service en Eureka y le reenvió la petición. Vemos que la laptop tiene **50 unidades disponibles** y ninguna reservada. Vamos a recordar este número."

**Petición 3: balanceo de carga**

- **GET** `http://localhost:8080/api/orders`, **enviar 4 veces seguidas**
- **Resultado esperado:** `200 OK` (puede ser una lista vacía `[]`)

> "Ahora repetimos la misma consulta varias veces y miramos el header `X-Instance-Id`. La primera la atendió `order-service-1`, la segunda `order-service-2`, y luego se repite el ciclo. Esto es el **balanceo round-robin**: el gateway reparte las peticiones por turnos entre las instancias registradas, así ninguna se sobrecarga."

---

## 3. Allison: Pedido, reserva de stock, escritura y lectura crítica (1:40 – 3:00)

**Petición 4: crear un pedido (comunicación entre servicios)**

- **POST** `http://localhost:8080/api/orders`
- **Headers:** `Content-Type: application/json` y `Idempotency-Key: video-001`
- **Resultado esperado:** `201 Created`, con `id`, `orderNumber`, `"status": "CONFIRMED"`, `"totalAmount": 3799.98` e `items`. Header `X-Database-Node: PRIMARY`.

> "Creamos un pedido de dos laptops. Fíjense que en el cuerpo **no enviamos el precio**. Para crear el pedido, order-service llamó a inventory-service, que reservó las dos unidades y devolvió el precio oficial. Por eso el total es 3799.98, es decir, dos por 1899.99.
> El **201 Created** indica que el pedido se creó por primera vez, y el estado CONFIRMED que el stock quedó reservado. El header `X-Database-Node: PRIMARY` confirma que **la escritura se hizo en el primario**. Anotamos el `id` que devolvió."

**Petición 5: comprobar que se descontó el stock**

- **GET** `http://localhost:8080/api/inventory/PROD-001`
- **Resultado esperado:** `"stock": 48`, `"reservedStock": 2`

> "Consultamos el producto otra vez. El stock bajó de 50 a **48** y aparecen **2 reservadas**. La operación tocó los dos servicios."

**Petición 6: reenviar el mismo pedido (idempotencia)**

- **POST** `http://localhost:8080/api/orders`, con **el mismo body y el mismo** `Idempotency-Key: video-001`
- **Resultado esperado:** `200 OK` con **el mismo `id` y `orderNumber`** de la petición 4

> "Simulamos que el cliente reintenta por un corte de red y reenvía exactamente el mismo pedido con la misma clave. Ahora la respuesta es **200 OK, no 201**, y trae el **mismo id**. Eso significa que el sistema reconoció el pedido y devolvió el existente, sin crear uno nuevo."

**Petición 7: verificar que no se reservó stock otra vez**

- **GET** `http://localhost:8080/api/inventory/PROD-001`
- **Resultado esperado:** sigue en `"stock": 48` y `"reservedStock": 2`

> "La prueba definitiva está en inventario. El stock **sigue en 48**: el reintento no descontó otras dos unidades. Sin esta protección, el cliente habría pagado dos veces."

**Petición 8: lectura crítica en el primario**

- **GET** `http://localhost:8080/api/orders/{id}` (reemplazar `{id}` por el id de la petición 4)
- **Header:** `X-Consistency: critical`
- **Resultado esperado:** `200 OK` con el pedido. Header `X-Database-Node: PRIMARY`.

> "Por último, leemos el pedido justo después de crearlo. Las réplicas pueden tardar unos milisegundos en recibir la copia, así que con el header `X-Consistency: critical` pedimos leer **desde el primario**. El header de respuesta lo confirma: PRIMARY. Así garantizamos que el usuario siempre ve lo que acaba de escribir."

**Petición 9 (contraste): lectura ordinaria en réplica**

- **GET** `http://localhost:8080/api/orders`, enviar 2 veces
- **Resultado esperado:** `200 OK`, con `X-Database-Node` alternando entre `REPLICA_1` y `REPLICA_2`, más `X-Replication-Lag-Ms`

> "En cambio, una consulta normal **se atiende desde las réplicas**, alternando entre la 1 y la 2. El header `X-Replication-Lag-Ms` indica cuánto retraso tiene esa réplica. Así el primario queda libre para las escrituras."

---

## 4. Andy: Caída y recuperación (3:00 – 4:15)

**a) Caída de una instancia de pedidos**

Terminal:
```bash
docker stop order-service-1
```

- **GET** `http://localhost:8080/api/orders`, enviar 4 veces
- **Resultado esperado:** `200 OK` todas las veces, siempre con `X-Instance-Id: order-service-2:8083`

> "Apagamos la instancia 1 de pedidos. Seguimos consultando y **ninguna petición falla**: todas responden 200, ahora solo desde la instancia 2. Esto ocurre porque el gateway reintenta automáticamente en otra instancia mientras Eureka retira la caída de su registro. Para el usuario, la caída es invisible."

```bash
docker start order-service-1
```

> "La encendemos de nuevo. En unos segundos vuelve a aparecer en Eureka y el `X-Instance-Id` vuelve a alternar entre las dos instancias. El sistema se recupera sin intervención manual."

**b) Caída de una réplica PostgreSQL**

```bash
docker stop postgres-replica1
```

- **GET** `http://localhost:8080/api/orders`, enviar 4 veces
- **Resultado esperado:** `200 OK`, siempre con `X-Database-Node: REPLICA_2`

> "Ahora apagamos la réplica 1. Las consultas siguen respondiendo 200, pero todas desde `REPLICA_2`. La aplicación detectó la réplica caída y **la sacó del reparto de lecturas**. Las escrituras no se ven afectadas porque van al primario. Si cayeran las dos réplicas, las lecturas pasarían al primario."

Opcional, para mostrar el registro: `docker logs --tail 20 order-service-2`

```bash
docker start postgres-replica1
```

> "Al encenderla, la aplicación la vigila. Cuando pasa dos chequeos seguidos, unos cuatro segundos, la reincorpora, y vemos otra vez `REPLICA_1` en las respuestas."

---

## 5. Yandris: Conclusiones y límites observados (4:15 – 5:00)

> "Para cerrar, resumimos lo que aprendimos.
> **Decisiones implementadas:** separar las escrituras en el primario y las lecturas en réplicas; ofrecer lectura crítica cuando se necesita el dato más reciente; usar claves de idempotencia para que un reintento no duplique pedidos ni stock; y reintentar en el gateway solo las consultas, nunca la creación de pedidos, para no generar duplicados.
> **Límites observados:** el primario es un punto único de falla, porque si cae no se puede escribir; inventory-service tiene una sola instancia; las réplicas tienen un pequeño retraso; y Eureka tarda algunos segundos en detectar una instancia caída.
> **Mejoras posibles:** failover automático del primario, por ejemplo con Patroni; más instancias de inventario; métricas y monitoreo centralizados; y documentación OpenAPI. Gracias por su atención."

---

## Resumen de endpoints

| # | Método | URL completa | Headers / body | Respuesta esperada |
|---|---|---|---|---|
| – | GET | `http://localhost:8761` | — | Panel de Eureka |
| 1 | GET | `http://localhost:8080/actuator/health` | — | 200, `UP` |
| 2 | GET | `http://localhost:8080/api/inventory/PROD-001` | — | 200, stock 50 |
| 3 | GET | `http://localhost:8080/api/orders` | — | 200, `X-Instance-Id` alterna |
| 4 | POST | `http://localhost:8080/api/orders` | `Idempotency-Key: video-001` + JSON | 201, `PRIMARY` |
| 5 | GET | `http://localhost:8080/api/inventory/PROD-001` | — | stock 48, reservado 2 |
| 6 | POST | `http://localhost:8080/api/orders` | mismo key y body | 200, mismo id |
| 7 | GET | `http://localhost:8080/api/inventory/PROD-001` | — | stock sigue en 48 |
| 8 | GET | `http://localhost:8080/api/orders/{id}` | `X-Consistency: critical` | 200, `PRIMARY` |
| 9 | GET | `http://localhost:8080/api/orders` | — | `REPLICA_1` / `REPLICA_2` |

