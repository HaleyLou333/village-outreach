import 'package:flutter/material.dart';

import '../../../core/localization/app_language.dart';

class RequestTemplate {
  const RequestTemplate(this.enLabel, this.esLabel, this.enText, this.esText);
  final String enLabel, esLabel, enText, esText;
  String label(AppStrings strings) => strings.spanish ? esLabel : enLabel;
  String description(AppStrings strings) => strings.spanish ? esText : enText;
}

const requestTemplates = <String, List<RequestTemplate>>{
  'FOOD_ASSISTANCE': [
    RequestTemplate(
      'Groceries',
      'Alimentos',
      'I need help obtaining groceries for my household.',
      'Necesito ayuda para conseguir alimentos para mi hogar.',
    ),
    RequestTemplate(
      'Prepared meals',
      'Comidas preparadas',
      'I need help obtaining prepared meals.',
      'Necesito ayuda para conseguir comidas preparadas.',
    ),
  ],
  'TRANSPORTATION': [
    RequestTemplate(
      'Medical appointment',
      'Cita médica',
      'I need a ride to a medical appointment.',
      'Necesito transporte para una cita médica.',
    ),
    RequestTemplate(
      'Work transportation',
      'Transporte al trabajo',
      'I need help getting to and from work.',
      'Necesito ayuda para ir y volver del trabajo.',
    ),
  ],
  'CHILDCARE': [
    RequestTemplate(
      'Temporary childcare',
      'Cuidado temporal',
      'I am looking for temporary childcare assistance.',
      'Busco ayuda temporal con el cuidado infantil.',
    ),
    RequestTemplate(
      'After-school care',
      'Cuidado después de clases',
      'I need help arranging after-school care.',
      'Necesito ayuda para organizar el cuidado después de clases.',
    ),
  ],
  'DONATED_ITEMS': [
    RequestTemplate(
      'Clothing',
      'Ropa',
      'I am looking for donated clothing.',
      'Busco ropa donada.',
    ),
    RequestTemplate(
      'Household items',
      'Artículos del hogar',
      'I need help obtaining household items.',
      'Necesito ayuda para conseguir artículos del hogar.',
    ),
  ],
  'DELIVERY_HELP': [
    RequestTemplate(
      'Grocery delivery',
      'Entrega de alimentos',
      'I need help picking up and delivering groceries.',
      'Necesito ayuda para recoger y entregar alimentos.',
    ),
    RequestTemplate(
      'Essential supplies',
      'Artículos esenciales',
      'I need help with delivery of essential supplies.',
      'Necesito ayuda con la entrega de artículos esenciales.',
    ),
  ],
  'LOCAL_SERVICES': [
    RequestTemplate(
      'Yard work',
      'Trabajo de jardín',
      'I need help with basic yard work.',
      'Necesito ayuda con tareas básicas del jardín.',
    ),
    RequestTemplate(
      'Household tasks',
      'Tareas del hogar',
      'I need help with basic household tasks.',
      'Necesito ayuda con tareas básicas del hogar.',
    ),
  ],
};

/// Action-only dropdown: choosing a category never changes the draft.
class RequestTemplatePicker extends StatelessWidget {
  const RequestTemplatePicker({
    super.key,
    required this.category,
    required this.description,
    required this.enabled,
  });
  final String? category;
  final TextEditingController description;
  final bool enabled;

  Future<void> _apply(BuildContext context, RequestTemplate template) async {
    final strings = AppStrings.of(context);
    final previous = description.text;
    final replacement = template.description(strings);
    if (previous == replacement) return;
    if (previous.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(strings.replaceRequestDraft),
          content: Text(strings.replaceRequestDraftBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(strings.keepRequestDraft),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(strings.applyRequestTemplate),
            ),
          ],
        ),
      );
      if (!context.mounted ||
          confirmed != true ||
          description.text != previous) {
        return;
      }
    }
    description.value = TextEditingValue(
      text: replacement,
      selection: TextSelection.collapsed(offset: replacement.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final templates = requestTemplates[category];
    if (templates == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: strings.requestTemplate,
          border: const OutlineInputBorder(),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<RequestTemplate>(
            key: const Key('request-template-picker'),
            isExpanded: true,
            hint: Text(strings.chooseRequestTemplate),
            items: templates
                .map(
                  (template) => DropdownMenuItem(
                    value: template,
                    child: Text(
                      template.label(strings),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: enabled
                ? (template) async {
                    if (template != null) await _apply(context, template);
                  }
                : null,
          ),
        ),
      ),
    );
  }
}
