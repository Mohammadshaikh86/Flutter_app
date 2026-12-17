import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:contacts_manager/core/utils/contact_validators.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/presentation/providers/contact_form_controller.dart';
import 'package:contacts_manager/presentation/widgets/state_views.dart';

class ContactFormScreen extends ConsumerStatefulWidget {
  const ContactFormScreen({
    super.key,
    this.localId,
  });

  final String? localId;

  bool get isEditing => localId != null;

  @override
  ConsumerState<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends ConsumerState<ContactFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _companyController = TextEditingController();
  final _jobTitleController = TextEditingController();
  final _cityController = TextEditingController();
  final _addressController = TextEditingController();
  final _countryController = TextEditingController();

  bool _initialized = false;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _companyController.dispose();
    _jobTitleController.dispose();
    _cityController.dispose();
    _addressController.dispose();
    _countryController.dispose();
    super.dispose();
  }

  void _populateFromContact(Contact contact) {
    if (_initialized) return;
    _initialized = true;
    _firstNameController.text = contact.firstName;
    _lastNameController.text = contact.lastName;
    _emailController.text = contact.email;
    _phoneController.text = contact.phone;
    _companyController.text = contact.companyName ?? '';
    _jobTitleController.text = contact.jobTitle ?? '';
    _cityController.text = contact.city ?? '';
    _addressController.text = contact.addressLine ?? '';
    _countryController.text = contact.country ?? '';
  }

  Future<void> _submit() async {
    final formState = ref.read(contactFormControllerProvider);
    if (formState.isSubmitting) return;

    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    final draft = ContactDraft(
      firstName: _firstNameController.text.trim(),
      lastName: _lastNameController.text.trim(),
      email: _emailController.text.trim(),
      phone: _phoneController.text.trim(),
      companyName: _companyController.text.trim(),
      jobTitle: _jobTitleController.text.trim(),
      city: _cityController.text.trim(),
      addressLine: _addressController.text.trim(),
      country: _countryController.text.trim(),
    );

    final saved = await ref.read(contactFormControllerProvider.notifier).submit(
          existingLocalId: widget.localId,
          draft: draft,
        );

    if (saved != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isEditing ? 'Contact updated' : 'Contact saved',
          ),
        ),
      );
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final formState = ref.watch(contactFormControllerProvider);

    if (widget.isEditing) {
      final contactAsync =
          ref.watch(contactDetailStreamProvider(widget.localId!));
      return Scaffold(
        appBar: AppBar(title: const Text('Edit Contact')),
        body: contactAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => StateView(
            icon: Icons.error_outline,
            title: 'Could Not Load Contact',
            subtitle: err.toString(),
            isError: true,
          ),
          data: (contact) {
            if (contact == null) {
              return const StateView(
                icon: Icons.person_off_outlined,
                title: 'Contact Not Found',
                subtitle: 'This contact is no longer available.',
              );
            }
            _populateFromContact(contact);
            return _buildForm(context, formState);
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('New Contact')),
      body: _buildForm(context, formState),
    );
  }

  Widget _buildForm(BuildContext context, ContactFormState formState) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (formState.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    formState.errorMessage!,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _firstNameController,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'First Name *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    ContactValidators.validateName(v, fieldLabel: 'First name'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _lastNameController,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Last Name',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: ContactValidators.validateOptionalLastName,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Email *',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: ContactValidators.validateEmail,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Phone *',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: ContactValidators.validatePhone,
              ),
              const SizedBox(height: 20),
              Text(
                'Optional Details',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _companyController,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Company',
                  prefixIcon: Icon(Icons.business_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _jobTitleController,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Job Title',
                  prefixIcon: Icon(Icons.work_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cityController,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'City',
                  prefixIcon: Icon(Icons.location_city_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _addressController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Street Address',
                  prefixIcon: Icon(Icons.home_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _countryController,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Country',
                  prefixIcon: Icon(Icons.public_outlined),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: formState.isSubmitting ? null : _submit,
                icon: formState.isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  formState.isSubmitting
                      ? 'Saving...'
                      : widget.isEditing
                          ? 'Save Changes'
                          : 'Create Contact',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
