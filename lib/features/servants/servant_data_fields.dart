import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/person_name.dart';
import '../../core/utils/phone.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/date_picker.dart';
import '../../data/models/profile.dart';

/// The controllers behind the servant data fields, shared by the add form and
/// the edit screen so both ask for exactly the same things.
class ServantDataControllers {
  ServantDataControllers({
    String? address,
    String? confessor,
    String? occupation,
    this.birthDate,
  })  : address = TextEditingController(text: address),
        confessor = TextEditingController(text: confessor),
        occupation = TextEditingController(text: occupation);

  final TextEditingController address;
  final TextEditingController confessor;
  final TextEditingController occupation;
  DateTime? birthDate;

  void dispose() {
    address.dispose();
    confessor.dispose();
    occupation.dispose();
  }
}

/// بيانات الخادم: address, confessor, study/work, service year and birth date.
class ServantDataFields extends StatelessWidget {
  const ServantDataFields({
    super.key,
    required this.controllers,
    required this.onChanged,
    this.birthRequired = false,
  });

  final ServantDataControllers controllers;

  /// Called after the birth date changes so the parent can rebuild.
  final VoidCallback onChanged;

  /// A new servant must have a birth date. An edit does not insist on it, so a
  /// servant saved without one can still be changed; a stored one cannot be
  /// cleared.
  final bool birthRequired;

  Future<void> _pickBirthDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await pickDate(
      context: context,
      initialDatePickerMode: DatePickerMode.year,
      initialDate: controllers.birthDate ?? DateTime(now.year - 20),
      firstDate: DateTime(1940),
      lastDate: now,
    );
    if (picked != null) {
      controllers.birthDate = picked;
      onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final birth = controllers.birthDate;
    return SectionCard(
      title: AppStrings.servantData,
      icon: Icons.badge_rounded,
      accent: AppColors.navyLight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            AppStrings.servantDataHint,
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          FormField<DateTime>(
            validator: (_) => birthRequired && controllers.birthDate == null
                ? AppStrings.birthDateRequired
                : null,
            builder: (field) => InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                await _pickBirthDate(context);
                if (field.mounted && field.hasError) field.validate();
              },
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: AppStrings.birthDate,
                  errorText: field.errorText,
                  prefixIcon: const Icon(Icons.cake_outlined),
                ),
                child: Text(
                  birth == null ? '—' : AppDateUtils.formatDate(birth),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: controllers.address,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: AppStrings.address,
              helperText: AppStrings.optional,
              prefixIcon: Icon(Icons.home_outlined),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: controllers.confessor,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: AppStrings.confessor,
              helperText: AppStrings.optional,
              prefixIcon: Icon(Icons.church_outlined),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: controllers.occupation,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: AppStrings.occupation,
              helperText: AppStrings.optional,
              prefixIcon: Icon(Icons.work_outline),
            ),
          ),
        ],
      ),
    );
  }
}

/// A servant's name and mobile (with the e-mail shown, not editable), checked
/// against [servant]'s saved values. Used by «بياناتي» and the admin's edit.
class ServantNameFields extends StatelessWidget {
  const ServantNameFields({
    super.key,
    required this.servant,
    required this.name,
    required this.mobile,
  });

  final Profile servant;
  final TextEditingController name;
  final TextEditingController mobile;

  @override
  Widget build(BuildContext context) => SectionCard(
        child: Column(
          children: [
            TextFormField(
              controller: name,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: AppStrings.servantName,
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (value) => validatePersonName(
                value,
                requiredMessage: AppStrings.servantNameRequired,
                original: servant.fullName,
                gender: servant.gender,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: mobile,
              keyboardType: TextInputType.phone,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
              ],
              decoration: const InputDecoration(
                labelText: AppStrings.mobile,
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (value) =>
                  validateServantMobile(value, original: servant.mobile),
            ),
            if (servant.email != null) ...[
              const SizedBox(height: 4),
              InfoRow(
                label: AppStrings.email,
                value: servant.email,
                icon: Icons.alternate_email,
              ),
            ],
          ],
        ),
      );
}
