## RETO: BEYOND THE BROWSER

### Desarrollo de aplicaciones móviles y multiplataforma con autonomía offline

Desarrollo móvil Offline First Multiplataforma Resiliencia

## Índice

1.  [Descripción de la actividad](#01-descripción-de-la-actividad)
2.  [Objetivos de aprendizaje](#02-objetivos-de-aprendizaje)
3.  [Tecnologías permitidas](#03-tecnologías-permitidas)
4.  [Requisitos funcionales
    obligatorios](#04-requisitos-funcionales-obligatorios)
5.  [Requisitos no funcionales](#05-requisitos-no-funcionales)
6.  [Arquitectura de referencia](#06-arquitectura-de-referencia)
7.  [Restricciones de
    implementación](#07-restricciones-de-implementación)
8.  [Protocolo de pruebas de
    supervivencia](#08-protocolo-de-pruebas-de-supervivencia)
9.  [Desafíos adicionales](#09-desafíos-adicionales--opcionales)
10. [Autonomía de aprendizaje e inteligencia
    artificial](#10-autonomía-de-aprendizaje-e-inteligencia-artificial)
11. [Repositorio del proyecto](#11-repositorio-del-proyecto)
12. [Video de demostración y
    defensa](#12-video-de-demostración-y-defensa)
13. [Entrega en el aula virtual](#13-entrega-en-el-aula-virtual)
14. [Criterios de evaluación](#14-criterios-de-evaluación)

------------------------------------------------------------------------

### 01. Declarativa de la actividad

El desarrollo de aplicaciones distribuidas no se limita a la
construcción de servicios remotos o interfaces accesibles mediante un
navegador web. Los sistemas modernos deben proporcionar experiencias
funcionales desde diferentes dispositivos, plataformas y condiciones de
conectividad.

Como parte de este reto, cada equipo deberá diseñar, desarrollar,
compilar y distribuir una **aplicación móvil funcional**, utilizando
tecnologías modernas de desarrollo móvil o multiplataforma.

La aplicación deberá comunicarse con servicios remotos, consumir
información real, gestionar datos de manera persistente en el
dispositivo y mantener funcionalidades disponibles incluso cuando no
exista conexión a Internet o cuando el servidor se encuentre
temporalmente fuera de servicio.

Cada equipo tendrá libertad para definir el propósito, alcance
funcional, diseño y tecnología de su aplicación, siempre que cumpla los
requisitos establecidos en esta actividad.

Se permitirá reutilizar servicios, APIs y componentes desarrollados en
actividades anteriores, así como construir nuevos servicios cuando
resulte necesario.

**💡 El verdadero desafío**

Construir una aplicación que funcione cuando todos los servicios están
disponibles es relativamente sencillo. El reto consiste en diseñar una
aplicación que continúe siendo útil cuando la comunicación con el resto
del sistema se interrumpe.

### 02. Objetivos de aprendizaje

-   Explorar tecnologías modernas de desarrollo móvil y multiplataforma.
-   Construir aplicaciones capaces de ejecutarse de manera independiente
    del entorno de desarrollo.
-   Integrar clientes móviles con servicios remotos mediante contratos
    de comunicación.
-   Implementar mecanismos de persistencia y gestión local de
    información.
-   Diseñar aplicaciones capaces de operar ante fallos parciales de
    comunicación.
-   Aplicar principios de resiliencia, interoperabilidad, seguridad y
    separación de responsabilidades.
-   Comprender el proceso de compilación, empaquetado, distribución e
    instalación de aplicaciones.
-   Explorar las posibilidades de reutilización de código entre
    diferentes plataformas.

### 03. Tecnologías permitidas

Cada equipo podrá seleccionar una de las siguientes alternativas
tecnológicas de acuerdo con sus intereses, conocimientos y capacidades
de aprendizaje.

#### Ruta A --- Flutter

**Lenguaje:** Dart.

Desarrollo móvil, web y escritorio a partir de una base de código
compartida.

#### Ruta B --- React Native

**Lenguaje:** JavaScript o TypeScript.

Desarrollo móvil mediante React Native, con posibilidad de utilizar
Expo.

#### Ruta C --- Capacitor / Ionic

**Tecnologías:** HTML, CSS, JavaScript o TypeScript.

Desarrollo mediante Angular, React, Vue, Svelte u otro frontend
compatible, empaquetando localmente los recursos de la aplicación.

#### Ruta D --- PWA

**Tecnologías:** Stack web de libre elección.

Aplicación web progresiva con Service Worker, almacenamiento persistente
y mecanismos de funcionamiento offline. Deberá incluir una APK generada
mediante una estrategia de empaquetado compatible.

**Consideraciones tecnológicas:**

-   Los equipos podrán utilizar la misma tecnología.
-   No es obligatorio implementar la aplicación utilizando múltiples
    frameworks.
-   La compilación para Android será obligatoria.
-   La distribución para escritorio, iOS o plataformas adicionales será
    opcional.
-   No se requiere publicar la aplicación en tiendas oficiales.

### 04. Requisitos funcionales obligatorios

Todos los equipos deberán implementar los siguientes requisitos,
independientemente de la temática y tecnología seleccionadas.

  -----------------------------------------------------------------------------------------
  ID         Requisito           Descripción
  ---------- ------------------- ----------------------------------------------------------
  **RF01**   **Aplicación móvil  Generar una APK funcional que pueda instalarse y
             instalable**        ejecutarse en un dispositivo Android sin depender del
                                 entorno de desarrollo.

  **RF02**   **Navegación        Implementar al menos cinco pantallas funcionales,
             funcional**         coherentes con el propósito de la aplicación y conectadas
                                 mediante un sistema de navegación.

  **RF03**   **Autenticación**   Implementar un mecanismo de autenticación integrado con el
                                 backend y gestionar adecuadamente la sesión del usuario.

  **RF04**   **Integración con   Consumir información real desde servicios remotos mediante
             servicios remotos** una API. La aplicación deberá implementar operaciones de
                                 consulta y al menos una operación que modifique
                                 información del servidor.

  **RF05**   **Persistencia      Almacenar de manera persistente información obtenida desde
             local**             los servicios remotos. Los datos deberán conservarse
                                 después de cerrar y volver a iniciar la aplicación.

  **RF06**   **Inicio sin        Después de una primera inicialización exitosa, la
             conexión**          aplicación deberá poder cerrarse completamente y volver a
                                 ejecutarse sin conexión a Internet, respetando las
                                 políticas de acceso y sesión implementadas.

  **RF07**   **Consulta          Permitir la consulta y navegación sobre información
             offline**           previamente almacenada, incluyendo listados y detalles,
                                 sin realizar solicitudes exitosas al servidor.

  **RF08**   **Estado de         Informar al usuario cuando no exista conexión o cuando los
             conectividad**      servicios remotos no se encuentren disponibles.

  **RF09**   **Actualización de  Permitir actualizar los datos locales cuando se
             información**       restablezca la comunicación con el servidor, de manera
                                 automática o manual.

  **RF10**   **Última            Mostrar la fecha y hora de la última actualización exitosa
             actualización**     de la información consultada.

  **RF11**   **Degradación       Gestionar las funcionalidades que requieren comunicación
             controlada**        remota, evitando presentar operaciones como exitosas
                                 cuando no han sido confirmadas por el servidor.

  **RF12**   **Cierre de         Permitir finalizar la sesión, invalidando las credenciales
             sesión**            locales y evitando el acceso indebido a información
                                 perteneciente a otros usuarios del dispositivo.
  -----------------------------------------------------------------------------------------

#### 📶 Consideración especial: funcionamiento Offline First

La aplicación no deberá depender permanentemente de una conexión a
Internet para cargar su interfaz o consultar información previamente
obtenida.

Como mínimo, deberá garantizar los siguientes niveles de autonomía:

**Nivel 1 --- Interfaz offline:** iniciar la aplicación y navegar sin
conexión.

**Nivel 2 --- Lectura offline:** consultar información previamente
descargada y almacenada de manera persistente.

**Nivel 3 --- Escritura offline:** registrar operaciones localmente y
sincronizarlas posteriormente con el servidor. Este nivel será opcional.

**Importante:** mostrar únicamente un mensaje indicando que no existe
conexión no constituye una implementación suficiente de funcionamiento
offline.

### 05. Requisitos no funcionales

  -----------------------------------------------------------------------------------------------
  ID          Atributo de calidad     Criterio de cumplimiento
  ----------- ----------------------- -----------------------------------------------------------
  **RNF01**   **Disponibilidad        Las funcionalidades locales deberán mantenerse disponibles
              local**                 ante la pérdida de comunicación con los servicios remotos.

  **RNF02**   **Resiliencia**         La aplicación deberá gestionar fallos de conexión,
                                      respuestas inválidas, errores del servidor y tiempos de
                                      espera, sin cerrarse inesperadamente ni bloquear
                                      permanentemente la interfaz.

  **RNF03**   **Interoperabilidad**   La comunicación con los servicios remotos deberá realizarse
                                      mediante contratos y mecanismos de intercambio de
                                      información claramente definidos.

  **RNF04**   **Mantenibilidad**      Organizar el código separando la interfaz, lógica de
                                      aplicación, comunicación remota y persistencia local.

  **RNF05**   **Usabilidad**          Proporcionar una interfaz coherente, adaptable a
                                      dispositivos móviles, con navegación comprensible y
                                      retroalimentación ante las operaciones realizadas.

  **RNF06**   **Rendimiento**         Evitar solicitudes remotas innecesarias, cargas indefinidas
                                      y operaciones que bloqueen la interfaz. Configurar tiempos
                                      de espera finitos y mostrar indicadores de carga cuando
                                      corresponda.

  **RNF07**   **Seguridad**           Proteger las credenciales y tokens mediante mecanismos
                                      adecuados de almacenamiento, utilizar HTTPS para servicios
                                      remotos desplegados públicamente y evitar exponer secretos
                                      en el código fuente.

  **RNF08**   **Integridad de datos** Evitar la pérdida o corrupción de información local durante
                                      actualizaciones fallidas. Diferenciar los datos almacenados
                                      de aquellos confirmados recientemente por el servidor.

  **RNF09**   **Portabilidad**        Utilizar una tecnología compatible con el desarrollo móvil
                                      y documentar los destinos adicionales que admite,
                                      considerando las limitaciones de las dependencias
                                      seleccionadas.

  **RNF10**   **Observabilidad**      Incorporar registros que permitan identificar errores de
                                      comunicación, consultas locales, actualizaciones de
                                      información y eventos relevantes, sin exponer información
                                      sensible.

  **RNF11**   **Independencia de      La aplicación compilada deberá ejecutarse sin requerir un
              ejecución**             IDE, servidor de desarrollo, Expo Go o servicio equivalente
                                      para cargar su interfaz.
  -----------------------------------------------------------------------------------------------

### 06. Arquitectura de referencia

La aplicación deberá contar con una organización arquitectónica que
permita gestionar de manera diferenciada las fuentes de información
locales y remotas.

**📱 Capa de presentación**\
Pantallas, componentes y navegación

↓

**Lógica de aplicación**\
Reglas, estados y operaciones

↓

**Repositorio o gestor de datos**\
Coordinación de fuentes locales y remotas

↙          ↘

**💾 Fuente local**\
Persistencia en el dispositivo

**☁️ Fuente remota**\
APIs y servicios distribuidos

Esta arquitectura constituye una referencia conceptual. Los equipos
podrán utilizar otros patrones y estructuras, siempre que exista una
separación adecuada de responsabilidades.

Se podrán emplear mecanismos como SQLite, Drift, Room, IndexedDB u otras
soluciones de persistencia compatibles con la tecnología seleccionada.
En aplicaciones web progresivas, deberá considerarse adicionalmente el
almacenamiento de recursos mediante Service Workers y Cache Storage.

### 07. Restricciones de implementación

#### ⛔ No se considerarán soluciones válidas

-   Aplicaciones que únicamente encapsulen una página web remota dentro
    de un WebView.
-   Aplicaciones que requieran permanentemente un servidor de desarrollo
    para iniciar.
-   Interfaces que no puedan cargarse cuando no existe conexión a
    Internet, después de su inicialización.
-   Aplicaciones que utilicen arreglos estáticos o datos simulados como
    sustituto del consumo de servicios reales.
-   Soluciones que únicamente almacenen información en memoria temporal.
-   Aplicaciones que presenten pantallas en blanco, cierres inesperados
    o cargas indefinidas ante fallos de comunicación.
-   Proyectos que únicamente puedan ejecutarse desde Expo Go, un IDE o
    herramientas de desarrollo equivalentes.
-   Repositorios que expongan contraseñas, claves privadas, tokens o
    credenciales sensibles.

**✅ Uso permitido de tecnologías web**

Se permitirá utilizar WebView, Ionic, Capacitor y otras tecnologías de
empaquetado web, siempre que los recursos necesarios para iniciar y
utilizar la interfaz se encuentren disponibles localmente y se cumplan
los requisitos de autonomía offline establecidos.

### 08. Protocolo de pruebas de supervivencia

Cada equipo deberá demostrar mediante pruebas funcionales que la
aplicación responde adecuadamente ante diferentes condiciones de
operación.

  --------------------------------------------------------------------------------------------------------------------------
  [Prueba](https://eva.upse.edu.ec/mod/quiz/view.php?id=139437 "Prueba")   Procedimiento             Resultado esperado
  ------------------------------------------------------------------------ ------------------------- -----------------------
  P01                                                                      Instalar la APK en un     La aplicación se
                                                                           dispositivo Android.      instala y ejecuta
                                                                                                     correctamente.

  P02                                                                      Autenticarse y consultar  Se obtienen datos
                                                                           información remota.       reales del servidor.

  P03                                                                      Activar el modo avión y   La aplicación reconoce
                                                                           verificar que Wi-Fi y     o gestiona la pérdida
                                                                           datos móviles estén       de conectividad.
                                                                           desactivados.             

  P04                                                                      Cerrar completamente la   La interfaz se carga
                                                                           aplicación y volver a     correctamente sin
                                                                           iniciarla sin conexión.   depender del servidor.

  P05                                                                      Navegar y consultar       Los datos persisten y
                                                                           información almacenada.   pueden consultarse sin
                                                                                                     Internet.

  P06                                                                      Intentar ejecutar una     La operación se
                                                                           operación que requiere    gestiona adecuadamente
                                                                           confirmación remota.      sin comunicar un éxito
                                                                                                     inexistente.

  P07                                                                      Restablecer la conexión y Se recupera la
                                                                           actualizar la             comunicación y se
                                                                           información.              actualizan los datos
                                                                                                     locales.

  P08                                                                      Modificar un dato en el   El cambio se refleja en
                                                                           servidor y actualizar     la aplicación y en su
                                                                           desde la aplicación.      almacenamiento local.

  P09                                                                      Detener el backend propio La aplicación conserva
                                                                           o simular su              las funcionalidades
                                                                           indisponibilidad          locales y gestiona el
                                                                           manteniendo Internet      fallo remoto.
                                                                           activo.                   

  P10                                                                      Restablecer el            La aplicación puede
                                                                           funcionamiento del        recuperar la
                                                                           backend.                  comunicación sin
                                                                                                     necesidad de
                                                                                                     reinstalarse.
  --------------------------------------------------------------------------------------------------------------------------

**⚠️ Tener Internet no significa que el servidor esté disponible.**

Los equipos deberán demostrar tanto la pérdida de conectividad del
dispositivo como la indisponibilidad de los servicios remotos. Ambos
representan escenarios diferentes dentro de una arquitectura
distribuida.

### 09. Desafíos adicionales --- Opcionales

#### 🚀 Llevar la aplicación al siguiente nivel

Los equipos interesados en ampliar el alcance de su solución podrán
implementar funcionalidades adicionales.

-   Compilar y distribuir una versión ejecutable para Windows, Linux o
    macOS.
-   Generar una versión adicional para iOS.
-   Distribuir una versión web o PWA adicional.
-   Permitir registrar y modificar información sin conexión.
-   Implementar una cola persistente de operaciones pendientes.
-   Sincronizar automáticamente las operaciones al recuperar la
    conexión.
-   Implementar mecanismos de idempotencia y resolución de conflictos.
-   Incorporar comunicación en tiempo real mediante WebSocket.
-   Integrar notificaciones o capacidades propias del dispositivo.

Para demostrar la distribución en escritorio, deberá presentarse un
ejecutable o instalador funcional. Abrir la aplicación desde un
navegador convencional no será considerado equivalente a una compilación
de escritorio.

### 10. Autonomía de aprendizaje e inteligencia artificial

Este reto busca que los estudiantes exploren tecnologías que
posiblemente no hayan utilizado anteriormente. No se espera que dominen
todas las herramientas desde el inicio, sino que desarrollen la
capacidad de investigar, aprender, experimentar y resolver problemas de
manera autónoma.

Se permite utilizar documentación oficial, tutoriales, repositorios de
referencia, asistentes de programación y herramientas de inteligencia
artificial durante todo el proceso de desarrollo.

Sin embargo, cada integrante deberá comprender las decisiones adoptadas,
la arquitectura implementada, los mecanismos de persistencia y el
comportamiento de la aplicación ante fallos.

**La inteligencia artificial es una herramienta de apoyo, no un
sustituto del criterio profesional.**

Como futuros ingenieros, deberán ser capaces de adaptarse a nuevas
tecnologías, validar las soluciones generadas y defender técnicamente
sus implementaciones.

### 11. Repositorio del proyecto

Cada equipo deberá publicar la totalidad del proyecto en un
**repositorio público de GitHub**.

El repositorio deberá contener, como mínimo:

-   Código fuente completo de la aplicación móvil.
-   Código fuente de los servicios desarrollados o enlaces públicos a
    los repositorios de los servicios reutilizados.
-   Archivos de configuración y dependencias necesarias.
-   Archivo de ejemplo de variables de entorno, cuando corresponda.
-   APK compilada y lista para instalar, preferentemente mediante GitHub
    Releases.
-   Ejecutables de plataformas adicionales, si fueron desarrollados.
-   Diagrama de arquitectura.
-   Evidencias de las pruebas realizadas.
-   Archivo README.md con la documentación completa.

**📂 Estructura referencial del repositorio**

    nombre-del-proyecto/
    ├── mobile/
    │   └── Código fuente de la aplicación
    ├── backend/
    │   └── Servicios desarrollados (si aplica)
    ├── docs/
    │   ├── arquitectura.md
    │   └── pruebas.md
    ├── assets/
    ├── .env.example
    ├── .gitignore
    └── README.md

    GitHub Releases:
    └── v1.0.0
        ├── aplicacion.apk
        └── ejecutable-escritorio.zip (opcional)

#### Contenido mínimo del README.md

1.  Nombre y descripción de la aplicación.
2.  Integrantes del equipo.
3.  Tecnologías utilizadas y justificación de su selección.
4.  Requisitos e instrucciones de instalación.
5.  Instrucciones de compilación y generación de la APK.
6.  Configuración de los servicios remotos.
7.  Descripción y diagrama de la arquitectura implementada.
8.  Mecanismos de persistencia local.
9.  Estrategia de funcionamiento offline.
10. Manejo de errores y recuperación de conectividad.
11. Resultados de las pruebas realizadas.
12. Limitaciones conocidas y funcionalidades adicionales.
13. Enlace de descarga de la APK.
14. Enlace al video de demostración.

### 12. Video de demostración y defensa

#### 🎥 Defensa técnica de la solución

Cada equipo deberá elaborar un video de entre **5 y 8 minutos** en el
que todos los integrantes participen en la explicación y demostración de
la solución desarrollada.

El video deberá incluir:

1.  Presentación general de la aplicación y su propósito.
2.  Tecnología seleccionada y justificación.
3.  Explicación de la arquitectura implementada.
4.  Demostración de la APK instalada en un dispositivo Android.
5.  Consumo de información real desde los servicios remotos.
6.  Explicación del mecanismo de almacenamiento persistente local.
7.  Demostración del funcionamiento en modo avión.
8.  Cierre y reapertura de la aplicación sin conexión.
9.  Consulta de información previamente almacenada.
10. Recuperación de conectividad y actualización de datos.
11. Demostración del comportamiento ante la indisponibilidad del
    backend.
12. Explicación de las funcionalidades adicionales, si corresponde.
13. Conclusiones técnicas y dificultades encontradas.

El video deberá mostrar el funcionamiento real de la aplicación. No se
considerará suficiente una presentación de diapositivas, capturas de
pantalla estáticas o una explicación exclusivamente teórica.

### 13. Entrega en el aula virtual

#### 📄 Único archivo que deberá entregarse en el aula virtual

Cada equipo deberá cargar un **documento PDF** que centralice los
enlaces públicos de los recursos desarrollados.

El documento deberá contener:

1.  Identificación de la asignatura.
2.  Nombre del proyecto.
3.  Nombres completos de los integrantes.
4.  Tecnología de desarrollo seleccionada.
5.  Breve descripción de la solución.
6.  Enlace público al repositorio de GitHub.
7.  Enlace público de descarga de la APK.
8.  Enlace público al video de demostración y defensa.
9.  Enlace a los ejecutables adicionales, si corresponde.

**Nombre sugerido del archivo:**

GrupoXX_BeyondTheBrowser.pdf

No será necesario cargar directamente al aula virtual el código fuente,
la APK, los ejecutables ni el video. Todos estos recursos deberán
encontrarse disponibles mediante los enlaces incluidos en el documento
PDF.

**⚠️ Verificación obligatoria de enlaces**

Antes de realizar la entrega, verificar todos los enlaces utilizando una
ventana de navegación privada o un dispositivo que no tenga iniciada la
sesión de los integrantes del equipo.

Los recursos deberán encontrarse disponibles sin solicitar permisos de
acceso adicionales. Los enlaces privados, eliminados, incorrectos o
inaccesibles impedirán verificar los criterios correspondientes de la
actividad.

### 14. Criterios de evaluación

  --------------------------------------------------------------------------
  Criterio                                                      Ponderación
  ------------------------------------------------------------ -------------
  Desarrollo móvil, compilación e instalación de la APK.          **20%**

  Funcionamiento y navegación sin conexión.                       **25%**

  Persistencia local y actualización de información.              **20%**

  Arquitectura, autenticación e integración con servicios         **15%**
  remotos.                                                     

  Resiliencia, gestión de fallos y recuperación.                  **10%**

  Experiencia de usuario y organización de la aplicación.         **5%**

  Documentación, repositorio y defensa técnica.                   **5%**

  **TOTAL**                                                      **100%**
  --------------------------------------------------------------------------

Las funcionalidades opcionales permitirán demostrar un mayor nivel de
exploración tecnológica y complejidad arquitectónica, pero no
sustituirán el cumplimiento de los requisitos obligatorios.

REFLEXIÓN FINAL

### No desarrollen únicamente una aplicación que consuma servicios.

Desarrollen una aplicación que siga siendo útil cuando esos servicios
dejan de responder.

Investigar · Aprender · Construir · Compilar · Distribuir · Evaluar

Universidad Estatal Península de Santa Elena\
Facultad de Sistemas y Telecomunicaciones\
Aplicaciones Distribuidas
