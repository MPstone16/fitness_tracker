import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/datasources/activity_permission.dart';
import '../../data/datasources/motion_sensor_datasource.dart';
import '../../data/datasources/voice_announcer.dart';
import '../../domain/entities/motion_activity.dart';
import '../cubit/activity_monitor_cubit.dart';
import 'fall_alert_dialog.dart';

/// Tarjeta del detector de actividad con aviso por voz y alerta de caídas.
/// Crea su propio [ActivityMonitorCubit] con las implementaciones reales.
class ActivityDetectorWidget extends StatelessWidget {
  const ActivityDetectorWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ActivityMonitorCubit(
        sensor: SensorsPlusMotionDataSource(),
        voice: FlutterTtsAnnouncer(),
        requestPermission: requestActivityPermission,
      ),
      child: const ActivityDetectorView(),
    );
  }
}

class ActivityDetectorView extends StatelessWidget {
  const ActivityDetectorView({super.key});

  static const _primary = Color(0xFF6366F1);

  @override
  Widget build(BuildContext context) {
    return BlocListener<ActivityMonitorCubit, ActivityMonitorState>(
      listenWhen: (prev, curr) => curr.fallCount > prev.fallCount,
      listener: (context, state) async {
        final cubit = context.read<ActivityMonitorCubit>();
        final isOk = await showFallAlertDialog(
          context,
          onReminder: cubit.remindFallConfirmation,
        );
        if (!cubit.isClosed) cubit.resolveFall(isOk: isOk);
      },
      child: BlocBuilder<ActivityMonitorCubit, ActivityMonitorState>(
        builder: (context, state) {
          final cubit = context.read<ActivityMonitorCubit>();
          return Card(
            elevation: 4,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  _Header(state: state, cubit: cubit),
                  const Divider(),
                  Icon(
                    _iconFor(state.announcedActivity),
                    size: 72,
                    color: _primary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    state.announcedActivity?.label ??
                        (state.isMonitoring ? 'Detectando...' : 'Inactivo'),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: _primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    state.statusMessage,
                    style: TextStyle(
                      color: state.isMonitoring ? Colors.green : Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (state.isMonitoring) _LiveReadings(state: state),
                  _Calibration(state: state, cubit: cubit),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static IconData _iconFor(MotionActivity? activity) {
    switch (activity) {
      case MotionActivity.still:
        return Icons.accessibility_new;
      case MotionActivity.walking:
        return Icons.directions_walk;
      case MotionActivity.running:
        return Icons.directions_run;
      case null:
        return Icons.sensors;
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.state, required this.cubit});

  final ActivityMonitorState state;
  final ActivityMonitorCubit cubit;

  @override
  Widget build(BuildContext context) {
    final running = state.isMonitoring;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Expanded(
          child: Text(
            'Detector de Actividad',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        ElevatedButton.icon(
          onPressed: state.isStarting
              ? null
              : (running ? cubit.stop : cubit.start),
          icon: Icon(running ? Icons.stop : Icons.play_arrow),
          label: Text(running ? 'Detener' : 'Iniciar'),
          style: ElevatedButton.styleFrom(
            backgroundColor: running ? Colors.red : Colors.green,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }
}

/// Lecturas en vivo: ayudan a calibrar los umbrales en cada teléfono.
class _LiveReadings extends StatelessWidget {
  const _LiveReadings({required this.state});

  final ActivityMonitorState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Lectura instantánea: ${state.currentReading?.label ?? '—'}'),
          Text('Variación (σ): ${state.stdDev.toStringAsFixed(2)} m/s²'),
          Text('Magnitud |a|: ${state.magnitude.toStringAsFixed(1)} m/s²'),
          if (state.voiceLanguage != null)
            Text('Voz: ${state.voiceLanguage}',
                style: TextStyle(color: Colors.grey[600], fontSize: 12)),
        ],
      ),
    );
  }
}

class _Calibration extends StatelessWidget {
  const _Calibration({required this.state, required this.cubit});

  final ActivityMonitorState state;
  final ActivityMonitorCubit cubit;

  @override
  Widget build(BuildContext context) {
    final config = state.config;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Calibración del sensor'),
      subtitle: const Text(
        'Ajusta la sensibilidad si tu teléfono detecta mal',
        style: TextStyle(fontSize: 12),
      ),
      children: [
        _slider(
          label: 'Quieto → caminando',
          value: config.stillMaxStdDev,
          min: 0.3,
          max: 3.0,
          unit: 'σ m/s²',
          onChanged: (v) {
            final walk = config.walkingMaxStdDev < v + 0.5
                ? v + 0.5
                : config.walkingMaxStdDev;
            cubit.updateConfig(
                config.copyWith(stillMaxStdDev: v, walkingMaxStdDev: walk));
          },
        ),
        _slider(
          label: 'Caminando → corriendo',
          value: config.walkingMaxStdDev,
          min: 2.0,
          max: 12.0,
          unit: 'σ m/s²',
          onChanged: (v) {
            if (v <= config.stillMaxStdDev + 0.5) return;
            cubit.updateConfig(config.copyWith(walkingMaxStdDev: v));
          },
        ),
        _slider(
          label: 'Umbral de impacto (caída)',
          value: config.impactThreshold,
          min: 15.0,
          max: 40.0,
          unit: 'm/s² (${(config.impactThreshold / 9.81).toStringAsFixed(1)} g)',
          onChanged: (v) => cubit.updateConfig(config.copyWith(impactThreshold: v)),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: cubit.testVoice,
            icon: const Icon(Icons.record_voice_over),
            label: const Text('Probar voz'),
          ),
        ),
      ],
    );
  }

  Widget _slider({
    required String label,
    required double value,
    required double min,
    required double max,
    required String unit,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: ${value.toStringAsFixed(1)} $unit',
            style: const TextStyle(fontSize: 13)),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: ((max - min) * 10).round(),
          onChanged: onChanged,
        ),
      ],
    );
  }
}
