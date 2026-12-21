<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:context-item use="required" and xsl:call-template without a
     context item (in a stylesheet function): XTTE3090 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:f="urn:f" exclude-result-prefixes="#all">
  <xsl:template name="t">
    <xsl:context-item use="required"/>
    <t/>
  </xsl:template>
  <xsl:function name="f:call">
    <xsl:call-template name="t"/>
  </xsl:function>
  <xsl:template match="/">
    <out><xsl:sequence select="f:call()"/></out>
  </xsl:template>
</xsl:stylesheet>
