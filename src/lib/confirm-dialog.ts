export interface ConfirmOptions {
	title: string;
	message: string;
	confirmLabel?: string;
	cancelLabel?: string;
	/** "danger" paints the confirm button red for destructive actions. */
	tone?: 'default' | 'danger';
}

/** Styled replacement for window.confirm. Resolves true only when the user confirms. */
export function confirmDialog(options: ConfirmOptions): Promise<boolean> {
	return new Promise((resolve) => {
		const previouslyFocused = document.activeElement as HTMLElement | null;
		const dialog = document.createElement('dialog');
		dialog.className = 'confirm-dialog';
		dialog.setAttribute('aria-labelledby', 'confirm-dialog-title');
		dialog.setAttribute('aria-describedby', 'confirm-dialog-message');

		const title = document.createElement('h2');
		title.id = 'confirm-dialog-title';
		title.textContent = options.title;
		const message = document.createElement('p');
		message.id = 'confirm-dialog-message';
		message.textContent = options.message;

		const actions = document.createElement('div');
		actions.className = 'confirm-dialog__actions';
		const cancel = document.createElement('button');
		cancel.type = 'button';
		cancel.className = 'button button--quiet';
		cancel.textContent = options.cancelLabel ?? 'Cancelar';
		const confirm = document.createElement('button');
		confirm.type = 'button';
		confirm.className = options.tone === 'danger' ? 'button button--danger' : 'button button--primary';
		confirm.textContent = options.confirmLabel ?? 'Confirmar';
		actions.append(cancel, confirm);
		dialog.append(title, message, actions);

		let result = false;
		cancel.addEventListener('click', () => dialog.close());
		confirm.addEventListener('click', () => { result = true; dialog.close(); });
		// Click on the backdrop (the dialog element itself) cancels.
		dialog.addEventListener('click', (event) => { if (event.target === dialog) dialog.close(); });
		dialog.addEventListener('close', () => {
			dialog.remove();
			previouslyFocused?.focus?.();
			resolve(result);
		});

		document.body.append(dialog);
		dialog.showModal();
		cancel.focus();
	});
}
