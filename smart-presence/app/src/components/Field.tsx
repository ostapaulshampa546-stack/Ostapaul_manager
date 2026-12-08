type Props = {
  name: string; label: string; type?: "text" | "tel" | "password"; help?: string; error?: string | null;
  autoComplete?: string; inputMode?: "numeric" | "tel" | "text"; placeholder?: string; defaultValue?: string;
  minLength?: number; maxLength?: number; required?: boolean;
};

/** Champ de formulaire : grande zone tactile, aide et erreur lues par les lecteurs d'écran. */
export function Field({ name, label, type = "text", help, error, ...rest }: Props) {
  const helpId = help ? `${name}-aide` : undefined;
  const errId = error ? `${name}-erreur` : undefined;
  return (
    <div>
      <label htmlFor={name}>{label}</label>
      <input id={name} name={name} type={type} aria-invalid={error ? true : undefined}
             aria-describedby={[helpId, errId].filter(Boolean).join(" ") || undefined}
             required={rest.required ?? true} {...rest} />
      {help && <p id={helpId} className="aide">{help}</p>}
      {error && <p id={errId} className="message erreur" role="alert">{error}</p>}
    </div>
  );
}

export function FormError({ error }: { error?: string | null }) {
  return error ? <p className="message erreur" role="alert">{error}</p> : null;
}
