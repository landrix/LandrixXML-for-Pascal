<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:function cache="yes" whose body makes a node: the result (here
     the generate-id of that node) is remembered as any other atomic
     result, so the same arguments give the same id. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f"
  expand-text="yes">

  <xsl:function name="f:id" cache="yes" as="xs:string">
    <xsl:param name="n" as="xs:integer"/>
    <xsl:variable name="e" as="element()"><e>{$n}</e></xsl:variable>
    <xsl:sequence select="generate-id($e)"/>
  </xsl:function>

  <xsl:template match="/">
    <out>{count(distinct-values((1, 1, 2, 1) ! f:id(.)))}</out>
  </xsl:template>

</xsl:stylesheet>
