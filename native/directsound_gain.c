/* DirectSound's documented centibel attenuation, at Godot's stereo bus boundary.
 * No panner, resampling, sample replacement, allocation or engine calls in DSP. */
#include "../engine/gdextension_interface.h"
#include <math.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>

typedef struct { float left, right; } Frame;
_Static_assert(sizeof(Frame) == 8, "Godot AudioFrame stereo float layout");
typedef struct { atomic_uint refs; _Atomic uint64_t parameters; } Gain;
typedef struct { Gain *gain; } Instance;
static GDExtensionClassLibraryPtr library;
static uintptr_t names[2], parents[2], process_name, instantiate_name, silence_name, empty_name, empty_string;
static GDExtensionInterfaceStringNameNewWithUtf8Chars name_new;
static GDExtensionInterfaceClassdbConstructObject3 object_new;
static GDExtensionInterfaceObjectSetInstance instance_set;
static GDExtensionInterfaceClassdbRegisterExtensionClass6 class_register;
static GDExtensionInterfaceClassdbRegisterExtensionClassMethod method_register;
static GDExtensionInterfaceClassdbUnregisterExtensionClass class_unregister;
static GDExtensionInterfaceRefSetObject ref_set;
static GDExtensionInterfaceObjectMethodBindPtrcall object_call;
static GDExtensionInterfaceVariantNewNil nil_new;
static GDExtensionInterfaceVariantGetType variant_type;
static GDExtensionTypeFromVariantConstructorFunc to_int;
static GDExtensionVariantFromTypeConstructorFunc from_bool;
static GDExtensionPtrConstructor string_new;
static GDExtensionPtrDestructor name_destroy, string_destroy;
static GDExtensionPtrOperatorEvaluator name_equal;
static GDExtensionMethodBindPtr notification, unreference;

static Gain *gain_new(void) {
    Gain *gain=calloc(1,sizeof(*gain));
    if(gain){atomic_init(&gain->refs,1);atomic_init(&gain->parameters,0);}
    return gain;
}
static void gain_release(Gain *gain) { if(gain && atomic_fetch_sub(&gain->refs,1)==1)free(gain); }
/* Public C entry is also the exact DSP core called by the AudioEffectInstance.
 * Inputs/outputs may alias. Pan is signed centibels, volume nonpositive centibels. */
__attribute__((visibility("default")))
void san9_directsound_process(const Frame *src, Frame *dst, int count, int pan, int volume) {
    const float left=(float)pow(10.0,(volume-(pan>0?pan:0))/2000.0);
    const float right=(float)pow(10.0,(volume+(pan<0?pan:0))/2000.0);
    for(int i=0;i<count;i++){dst[i].left=src[i].left*left;dst[i].right=src[i].right*right;}
}
static void process(GDExtensionClassInstancePtr pointer,const GDExtensionConstTypePtr *args,GDExtensionTypePtr result) {
    (void)result;Instance *instance=pointer;
    uint64_t packed=atomic_load_explicit(&instance->gain->parameters,memory_order_relaxed);
    san9_directsound_process(*(const Frame *const *)args[0],*(Frame *const *)args[1],
        (int)*(const int64_t *)args[2],(int32_t)packed,(int32_t)(packed>>32));
}
static void process_silence(GDExtensionClassInstancePtr pointer,const GDExtensionConstTypePtr *args,GDExtensionTypePtr result) {
    (void)pointer;(void)args;*(GDExtensionBool *)result=0;
}
static void postinitialize(GDExtensionObjectPtr object) {
    int64_t what=0;GDExtensionBool reversed=0;const void *args[]={&what,&reversed};
    object_call(notification,object,args,NULL);
}
static GDExtensionObjectPtr make_object(int kind,Gain *gain,GDExtensionBool post) {
    Instance *instance=calloc(1,sizeof(*instance));if(!instance)return NULL;
    instance->gain=gain;
    GDExtensionObjectPtr object=object_new(&parents[kind]);
    instance_set(object,&names[kind],instance);
    if(post)postinitialize(object);
    return object;
}
static GDExtensionObjectPtr create(void *userdata,GDExtensionBool post) {
    Gain *gain=gain_new();if(!gain)return NULL;
    GDExtensionObjectPtr object=make_object((int)(uintptr_t)userdata,gain,post);
    if(!object)gain_release(gain);return object;
}
static void destroy(void *unused,GDExtensionClassInstancePtr pointer) {
    (void)unused;Instance *instance=pointer;gain_release(instance->gain);free(instance);
}
static void instantiate(GDExtensionClassInstancePtr pointer,const GDExtensionConstTypePtr *args,GDExtensionTypePtr result) {
    (void)args;Instance *instance=pointer;
    atomic_fetch_add(&instance->gain->refs,1);
    GDExtensionObjectPtr object=make_object(1,instance->gain,1);
    if(!object){gain_release(instance->gain);ref_set(result,NULL);return;}
    /* construct_object3 owns one reference; Ref return acquires its own. */
    ref_set(result,object);GDExtensionBool retained;object_call(unreference,object,NULL,&retained);
}
static int equal_name(GDExtensionConstStringNamePtr a,uintptr_t *b) {
    GDExtensionBool equal=0;name_equal(a,b,&equal);return equal;
}
static GDExtensionClassCallVirtual virtual_method(void *userdata,GDExtensionConstStringNamePtr name,uint32_t hash) {
    (void)hash;
    if((uintptr_t)userdata==0)return equal_name(name,&instantiate_name)?instantiate:NULL;
    if(equal_name(name,&process_name))return process;
    return equal_name(name,&silence_name)?process_silence:NULL;
}
static void setter(void *userdata,GDExtensionClassInstancePtr pointer,const GDExtensionConstVariantPtr *args,
        GDExtensionInt count,GDExtensionVariantPtr result,GDExtensionCallError *error) {
    error->error=GDEXTENSION_CALL_OK;
    if(count!=1){error->error=count<1?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;error->expected=1;nil_new(result);return;}
    GDExtensionBool ok=0;
    if(variant_type(args[0])==GDEXTENSION_VARIANT_TYPE_INT){
        int64_t value;to_int(&value,(void *)args[0]);int pan=(uintptr_t)userdata==0;
        if(value>=-10000 && value<=(pan?10000:0)){
            Gain *gain=((Instance *)pointer)->gain;uint64_t old=atomic_load(&gain->parameters),next;
            do{next=pan?(old&UINT64_C(0xffffffff00000000))|(uint32_t)(int32_t)value:
                (old&UINT64_C(0xffffffff))|((uint64_t)(uint32_t)(int32_t)value<<32);
            }while(!atomic_compare_exchange_weak(&gain->parameters,&old,next));ok=1;
        }
    }
    from_bool(result,&ok);
}
static GDExtensionPropertyInfo property(GDExtensionVariantType type) {
    return (GDExtensionPropertyInfo){type,&empty_name,&empty_name,0,&empty_string,6};
}
static void initialize(void *unused,GDExtensionInitializationLevel level) {
    (void)unused;if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    name_new(&names[0],"San9DirectSoundGain");name_new(&parents[0],"AudioEffect");
    name_new(&names[1],"San9DirectSoundGainInstance");name_new(&parents[1],"AudioEffectInstance");
    name_new(&instantiate_name,"_instantiate");name_new(&process_name,"_process");name_new(&silence_name,"_process_silence");
    name_new(&empty_name,"");string_new(&empty_string,NULL);
    for(int kind=0;kind<2;kind++){
        GDExtensionClassCreationInfo6 info={0};info.is_exposed=kind==0;
        info.class_userdata=(void *)(uintptr_t)kind;info.create_instance_func=create;info.free_instance_func=destroy;info.get_virtual_func=virtual_method;
        class_register(library,&names[kind],&parents[kind],&info);
    }
    const char *methods[]={"set_native_pan","set_native_volume"};
    for(uintptr_t i=0;i<2;i++){
        uintptr_t name;name_new(&name,methods[i]);GDExtensionPropertyInfo arg=property(GDEXTENSION_VARIANT_TYPE_INT),ret=property(GDEXTENSION_VARIANT_TYPE_BOOL);
        GDExtensionClassMethodArgumentMetadata metadata=GDEXTENSION_METHOD_ARGUMENT_METADATA_INT_IS_INT64;
        GDExtensionClassMethodInfo info={0};info.name=&name;info.method_userdata=(void *)i;info.call_func=setter;
        info.method_flags=GDEXTENSION_METHOD_FLAG_NORMAL;info.has_return_value=1;info.return_value_info=&ret;
        info.argument_count=1;info.arguments_info=&arg;info.arguments_metadata=&metadata;
        method_register(library,&names[0],&info);name_destroy(&name);
    }
}
static void deinitialize(void *unused,GDExtensionInitializationLevel level) {
    (void)unused;if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    for(int i=1;i>=0;i--){class_unregister(library,&names[i]);name_destroy(&names[i]);name_destroy(&parents[i]);}
    name_destroy(&instantiate_name);name_destroy(&process_name);name_destroy(&silence_name);name_destroy(&empty_name);string_destroy(&empty_string);
}
__attribute__((visibility("default")))
GDExtensionBool san9_directsound_gain_init(GDExtensionInterfaceGetProcAddress get,GDExtensionClassLibraryPtr lib,GDExtensionInitialization *init) {
    library=lib;
    #define LOAD(variable,type,name) variable=(type)get(name)
    LOAD(name_new,GDExtensionInterfaceStringNameNewWithUtf8Chars,"string_name_new_with_utf8_chars");
    LOAD(object_new,GDExtensionInterfaceClassdbConstructObject3,"classdb_construct_object3");
    LOAD(instance_set,GDExtensionInterfaceObjectSetInstance,"object_set_instance");
    LOAD(class_register,GDExtensionInterfaceClassdbRegisterExtensionClass6,"classdb_register_extension_class6");
    LOAD(method_register,GDExtensionInterfaceClassdbRegisterExtensionClassMethod,"classdb_register_extension_class_method");
    LOAD(class_unregister,GDExtensionInterfaceClassdbUnregisterExtensionClass,"classdb_unregister_extension_class");
    LOAD(ref_set,GDExtensionInterfaceRefSetObject,"ref_set_object");
    LOAD(object_call,GDExtensionInterfaceObjectMethodBindPtrcall,"object_method_bind_ptrcall");
    LOAD(nil_new,GDExtensionInterfaceVariantNewNil,"variant_new_nil");LOAD(variant_type,GDExtensionInterfaceVariantGetType,"variant_get_type");
    GDExtensionInterfaceGetVariantFromTypeConstructor from=(GDExtensionInterfaceGetVariantFromTypeConstructor)get("get_variant_from_type_constructor");
    GDExtensionInterfaceGetVariantToTypeConstructor to=(GDExtensionInterfaceGetVariantToTypeConstructor)get("get_variant_to_type_constructor");
    GDExtensionInterfaceVariantGetPtrConstructor constructor=(GDExtensionInterfaceVariantGetPtrConstructor)get("variant_get_ptr_constructor");
    GDExtensionInterfaceVariantGetPtrDestructor destructor=(GDExtensionInterfaceVariantGetPtrDestructor)get("variant_get_ptr_destructor");
    GDExtensionInterfaceVariantGetPtrOperatorEvaluator evaluator=(GDExtensionInterfaceVariantGetPtrOperatorEvaluator)get("variant_get_ptr_operator_evaluator");
    GDExtensionInterfaceClassdbGetMethodBind method=(GDExtensionInterfaceClassdbGetMethodBind)get("classdb_get_method_bind");
    #undef LOAD
    from_bool=from(GDEXTENSION_VARIANT_TYPE_BOOL);to_int=to(GDEXTENSION_VARIANT_TYPE_INT);
    string_new=constructor(GDEXTENSION_VARIANT_TYPE_STRING,0);string_destroy=destructor(GDEXTENSION_VARIANT_TYPE_STRING);name_destroy=destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    name_equal=evaluator(GDEXTENSION_VARIANT_OP_EQUAL,GDEXTENSION_VARIANT_TYPE_STRING_NAME,GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    uintptr_t name,type;name_new(&type,"Object");name_new(&name,"notification");notification=method(&type,&name,4023243586);name_destroy(&type);name_destroy(&name);
    name_new(&type,"RefCounted");name_new(&name,"unreference");unreference=method(&type,&name,2240911060);name_destroy(&type);name_destroy(&name);
    if(!notification||!unreference||!name_equal)return 0;
    init->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;init->initialize=initialize;init->deinitialize=deinitialize;init->userdata=NULL;return 1;
}
