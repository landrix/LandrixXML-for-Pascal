<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- namespace nodes in a raw result: only the adaptive method writes them -->
  <xsl:output method="adaptive"/>
  <xsl:template match="/">
    <xsl:namespace name="own" select="'urn:own'"/>
    <xsl:sequence select="/*/*[1]/namespace::*, 1, map{'a': /*/namespace::p}, [/*/namespace::p]"/>
  </xsl:template>
</xsl:stylesheet>
