-- V61.1 · Activar cuenta: avisar si el correo o el usuario ya están asignados a otra cuenta
-- (antes Supabase respondía "Database error saving new user" o un falso "Cuenta creada").
create or replace function public.validar_acceso_pendiente(p_usuario text, p_email text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare a accesos_pendientes;
begin
  select * into a from accesos_pendientes
   where lower(email) = lower(trim(p_email)) and lower(usuario) = lower(trim(p_usuario));
  if a.id is null then
    return jsonb_build_object('valido', false, 'mensaje', 'No existe un acceso preparado con ese usuario y correo. Pídelo al administrador.');
  end if;
  if a.consumido then
    return jsonb_build_object('valido', false, 'mensaje', 'Ese acceso ya fue activado. Inicia sesión con tu usuario o usa "Olvidé mi contraseña".');
  end if;
  if not a.activo then
    return jsonb_build_object('valido', false, 'mensaje', 'Ese acceso está dado de baja.');
  end if;
  if exists (select 1 from auth.users u where lower(u.email) = lower(trim(p_email))) then
    return jsonb_build_object('valido', false, 'motivo', 'CORREO_ASIGNADO', 'mensaje',
      'El correo ' || lower(trim(p_email)) || ' ya fue asignado a otra cuenta. Un correo solo puede usarse una vez: pide al administrador que te asigne otro correo.');
  end if;
  if exists (select 1 from perfiles p where lower(p.usuario) = lower(trim(p_usuario))
              and p.id is distinct from a.perfil_anterior_id) then
    return jsonb_build_object('valido', false, 'motivo', 'USUARIO_ASIGNADO', 'mensaje',
      'El usuario ' || lower(trim(p_usuario)) || ' ya está activado en otra cuenta. Inicia sesión con él o pide al administrador que lo revise.');
  end if;
  return jsonb_build_object('valido', true, 'mensaje', 'ok');
end $function$;

-- Para el administrador: ¿el correo o el usuario ya están ocupados? (al dar de alta un acceso)
create or replace function public.acceso_disponible(p_usuario text, p_email text, p_excluir uuid default null)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if not public.tiene_permiso('administrar_usuarios') then
    return jsonb_build_object('ok', true);
  end if;
  if p_email is not null and exists (select 1 from auth.users u where lower(u.email) = lower(trim(p_email))) then
    return jsonb_build_object('ok', false, 'mensaje', 'El correo ' || lower(trim(p_email)) || ' ya está asignado a otra cuenta.');
  end if;
  if p_email is not null and exists (select 1 from accesos_pendientes a where lower(a.email) = lower(trim(p_email))
         and not a.consumido and a.id is distinct from p_excluir and lower(a.usuario) <> lower(trim(coalesce(p_usuario,'')))) then
    return jsonb_build_object('ok', false, 'mensaje', 'El correo ' || lower(trim(p_email)) || ' ya está asignado a otro acceso pendiente.');
  end if;
  return jsonb_build_object('ok', true);
end $function$;
grant execute on function public.acceso_disponible(text, text, uuid) to authenticated;
