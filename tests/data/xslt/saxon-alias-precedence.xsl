<?xml version="1.0" encoding="UTF-8"?>
<!-- two imported aliases of one precedence for one namespace with
     different results are no error when an alias of higher precedence
     replaces them (here with the result of the second of them) -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:a="urn:a" xmlns:s="urn:s">
  <xsl:import href="_namespace-alias-conflict.xsl"/>
  <xsl:namespace-alias stylesheet-prefix="a" result-prefix="s"/>
  <xsl:template match="/">
    <a:out/>
  </xsl:template>
</xsl:stylesheet>
