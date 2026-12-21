<?xml version="1.0" encoding="UTF-8"?>
<!-- a function named in xsl:expose without its arity (erratum E36): XTSE3020 -->
<xsl:package version="3.0" declared-modes="no" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">
  <xsl:function name="f:f"><xsl:sequence select="1"/></xsl:function>
  <xsl:template match="/"><out/></xsl:template>
  <xsl:expose component="function" names="f:f" visibility="public"/>
</xsl:package>
