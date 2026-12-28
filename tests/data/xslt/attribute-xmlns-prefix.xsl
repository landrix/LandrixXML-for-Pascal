<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- xsl:attribute with the prefix xmlns: an attribute with a generated
       prefix, no namespace declaration -->
  <xsl:template match="/">
    <xsl:param name="p" select="'xmlns'"/>
    <xsl:variable name="v" as="element()"><e><xsl:attribute name="xmlns:c" namespace="urn:u" select="1"/></e></xsl:variable>
    <out>
      <xsl:attribute name="xmlns:a" namespace="urn:w" select="1"/>
      <xsl:attribute name="{$p}:b" namespace="urn:v" select="2"/>
      <xsl:value-of select="$v/@*/local-name(), count($v/namespace::*)"/>
    </out>
  </xsl:template>
</xsl:stylesheet>
