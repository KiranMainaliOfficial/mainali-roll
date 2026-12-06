import 'package:flutter/material.dart';
/// Loading skeletons (v2): pulsing placeholder cards shown while results stream in.
/// Cheap by design — one AnimationController for the whole list, no per-card timers,
/// so skeletons *save* battery/memory instead of costing it.
class SkeletonList extends StatefulWidget { final int count; const SkeletonList({super.key, this.count=6}); @override State<SkeletonList> createState()=>_SkeletonListState(); }
class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _c=AnimationController(vsync:this, duration:const Duration(milliseconds:900))..repeat(reverse:true);
  @override void dispose(){ _c.dispose(); super.dispose(); }
  @override Widget build(BuildContext context)=>AnimatedBuilder(animation:_c, builder:(_,__) {
    final t=.45+.35*_c.value; final base=Theme.of(context).colorScheme.onSurface.withOpacity(.10*t*2);
    Widget bar(double w,double h)=>Container(width:w,height:h,decoration:BoxDecoration(color:base,borderRadius:BorderRadius.circular(6)));
    return ListView.builder(padding:const EdgeInsets.all(12), itemCount:widget.count, itemBuilder:(_,__)=>Card(child:Padding(padding:const EdgeInsets.all(16), child:Column(crossAxisAlignment:CrossAxisAlignment.start, children:[
      bar(double.infinity,14), const SizedBox(height:8), bar(180,14), const SizedBox(height:12),
      Row(children:[bar(44,18), const SizedBox(width:10), bar(52,12), const SizedBox(width:10), bar(38,12), const SizedBox(width:10), bar(46,12)]),
    ]))));
  });
}
class SkeletonLine extends StatelessWidget { final double width; const SkeletonLine({super.key, this.width=120});
  @override Widget build(BuildContext context)=>Container(width:width,height:12,decoration:BoxDecoration(color:Theme.of(context).colorScheme.onSurface.withOpacity(.12),borderRadius:BorderRadius.circular(6))); }
