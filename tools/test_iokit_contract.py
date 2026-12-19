from pathlib import Path
root=Path(__file__).resolve().parent.parent
for name,output in [('JiboMonitor/JMCollector.m','d'),('jmctl/main.c','pd')]:
 s=(root/name).read_text()
 assert '#include "JMIOKitABI.h"' in s,name
 assert 'typedef JMIOCreatePropertiesFn fn_props;' in s,name
 assert 'JMIOCopyProperties(props, svc, &'+output+')' in s,name
 assert 'props(svc, kCFAllocatorDefault' not in s,name
 assert 'typedef int (*fn_props)' not in s,name
print('PASS: app and helper use shared four-argument IOKit ABI wrapper')
