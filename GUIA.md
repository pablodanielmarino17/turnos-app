# Guía de instalación: app de turnos

Esta guía es para vos. Son los pasos que tenés que hacer con tu mail y tu contraseña. Todo es gratis.

## Qué hay en la carpeta

- `index.html`: la app. Sirve para reservar (con `?c=nombre-del-negocio`) y para el panel del dueño (sin esa parte).
- `config.js`: los dos datos de conexión con Supabase. Hay que completarlos.
- `supabase.sql`: crea la base de datos, las reglas de privacidad y las funciones de reserva.
- `GUIA.md`: esta guía.

## Paso 1: crear la base de datos (Supabase)

1. Entrá a supabase.com y creá una cuenta con tu mail (la elige y la confirma vos).
2. Creá un proyecto nuevo. Ponele un nombre (por ejemplo, `turnos`) y guardá la contraseña de la base en un lugar seguro.
3. Si te ofrece región, elegí una de América del Sur, si aparece.
4. Esperá a que termine de crearse (uno o dos minutos).
5. En el menú izquierdo, abrí **SQL Editor**, pegá todo el contenido de `supabase.sql` y tocá **Run**. Tiene que decir "Success".

## Paso 2: conectar la app con la base

1. En Supabase, abrí **Project Settings** y después **API**.
2. Copiá la **Project URL** y pegala en `config.js`, reemplazando `PEGAR_AQUI_URL_DEL_PROYECTO`.
3. Copiá la clave **anon public** y pegala en `config.js`, reemplazando `PEGAR_AQUI_CLAVE_ANON`.

La clave anon es pública por diseño. Lo que protege los datos son las reglas de `supabase.sql`. Nunca pegues la clave `service_role` en ningún archivo.

## Paso 3: publicar la app (GitHub Pages)

1. Entrá a github.com y creá una cuenta gratis.
2. Creá un repositorio nuevo, por ejemplo `turnos-app`. Tiene que ser **público** (en la cuenta gratuita, GitHub Pages solo funciona con repos públicos). Eso no expone datos: los datos están en Supabase, no en el código.
3. Subí los archivos `index.html`, `config.js` y `GUIA.md` (no hace falta subir `supabase.sql`, pero no molesta).
4. Entrá a **Settings**, después **Pages**. En **Source** elegí **Deploy from a branch**, rama `main`, carpeta `/ (root)`, y guardá.
5. Al rato, GitHub te muestra la dirección, algo como `https://tu-usuario.github.io/turnos-app/`.

## Paso 4: indicarle a Supabase cuál es la dirección de la app

Esto es necesario para que el link de ingreso por mail funcione.

1. En Supabase, abrí **Authentication**, después **URL Configuration**.
2. En **Site URL** poné la dirección de GitHub Pages del paso 3.
3. En **Redirect URLs** agregá la misma dirección.
4. Guardá.

## Paso 5: probar

1. Abrí `https://tu-usuario.github.io/turnos-app/` (sin nada más). Te pide tu mail. Escribilo y tocá **Enviarme el link**. Te llega un mail de Supabase; tocá el link. Entrás al panel.
2. En **Configuración** completá el nombre del negocio, la persona a cargo, los datos de contacto y la dirección del link (por ejemplo, `merol`). Elegí la paleta, subí el logo si querés y tocá **Guardar**.
3. En **Horarios** tildá los días y poné desde y hasta. Tocá **Guardar horarios**.
4. Abrí el link de reserva: `https://tu-usuario.github.io/turnos-app/?c=merol`. Desde otro celular o desde otra red, reservá un turno.
5. Volvé al panel y entrá a **Agenda**. Tiene que aparecer el turno, con botón de WhatsApp y botón para agregarlo a Google Calendar.

## Qué queda para una segunda etapa

- Que el turno se cargue solo en tu Google Calendar. Eso requiere crear credenciales en Google Cloud; lo hacés vos, siguiendo los pasos que te doy después.
- Los avisos automáticos al celular cada vez que alguien reserva.
- Una política de privacidad publicada (obligatoria para tratar datos personales). La redactamos juntos antes de usarla con pacientes o clientes reales.

## Cosas a tener en cuenta

- Esta versión no fue probada contra una base real todavía. La primera prueba de reserva es justamente para eso; si algo falla, mandame el mensaje de error.
- Los datos quedan guardados en servidores de Supabase, que pueden estar fuera de Argentina. Hay que informarlo en la política de privacidad.
- Si un consultorio tiene datos de salud, conviene no pedir más de lo necesario en el formulario.
