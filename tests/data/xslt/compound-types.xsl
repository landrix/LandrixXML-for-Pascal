<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<!-- function, map and array types in as attributes: an empty value
     passes where the occurrence allows it -->
<xsl:function name="f:count" as="xs:integer">
  <xsl:param name="m" as="map(*)?"/>
  <xsl:param name="a" as="array(xs:string)*"/>
  <xsl:sequence select="count(($m, $a))"/>
</xsl:function>
<xsl:function name="f:none" as="function(*)?">
  <xsl:sequence select="()"/>
</xsl:function>
<xsl:template match="/">
  <xsl:variable name="v" as="(function(xs:string) as item()*)?" select="()"/>
  <xsl:variable name="w" as="(map(xs:string, item()))*" select="()"/>
  <out>
    <v><xsl:value-of select="count($v)"/></v>
    <count><xsl:value-of select="f:count((), ())"/></count>
    <none><xsl:value-of select="empty(f:none())"/></none>
    <w><xsl:value-of select="count($w)"/></w>
  </out>
</xsl:template>
</xsl:stylesheet>
