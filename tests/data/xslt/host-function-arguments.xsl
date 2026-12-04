<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<xsl:output method="text"/>
<xsl:template match="/">
<xsl:value-of select="doc-available(xs:untypedAtomic('nope.xml')), doc-available#1(xs:untypedAtomic('nope.xml')), doc-available(xs:anyURI('nope.xml')), doc-available#1(xs:anyURI('nope.xml')), doc-available(?)(()), format-number#3(12, '0', ()), format-number(12, '0', ()), (let $f := format-number#3 return $f(12, '0', ())), function-available('document', 2), exists(function-lookup(QName('http://www.w3.org/2005/xpath-functions', 'document'), 2)), (for $f in (doc#1, doc-available#1, system-property#1, key#2, format-number#3) return $f instance of function(xs:string) as item()*)"/>
</xsl:template>
</xsl:stylesheet>
