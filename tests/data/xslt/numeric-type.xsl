<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<!-- xs:numeric as a declared type: untyped values (attributes, text)
     become xs:double, numbers keep their type, a string is an error -->
<xsl:function name="f:half" as="xs:numeric">
  <xsl:param name="n" as="xs:numeric"/>
  <xsl:sequence select="$n div 2"/>
</xsl:function>
<xsl:function name="f:kind" as="xs:string">
  <xsl:param name="n" as="xs:numeric?"/>
  <xsl:sequence select="if ($n instance of xs:integer) then 'integer' else if ($n instance of xs:decimal)
    then 'decimal' else if ($n instance of xs:float) then 'float' else if ($n instance of xs:double)
    then 'double' else 'empty'"/>
</xsl:function>
<xsl:template match="/">
  <xsl:variable name="v" as="xs:numeric*" select="doc/n, 3, 2.5"/>
  <out>
    <half><xsl:value-of select="f:half(doc/n[1]), f:half(7), f:half(xs:float(3))"/></half>
    <kinds><xsl:value-of select="f:kind(doc/n[1]), f:kind(@none), f:kind(1), f:kind(1.5), f:kind(xs:float(1)), f:kind(1e0)"/></kinds>
    <var><xsl:value-of select="for $x in $v return f:kind($x)"/></var>
    <sum><xsl:value-of select="sum($v)"/></sum>
    <test><xsl:value-of select="(doc/n ! xs:numeric(.)) instance of xs:double+"/></test>
  </out>
</xsl:template>
</xsl:stylesheet>
