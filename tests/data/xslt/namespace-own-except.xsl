<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a namespace node without a parent and a pattern with except -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/"><o>
  <xsl:variable name="v" as="node()"><xsl:namespace name="p" select="'urn:p'"/></xsl:variable>
  <xsl:apply-templates select="$v"/></o></xsl:template>
<xsl:template match="namespace-node() except namespace::xml"><m/></xsl:template>
</xsl:stylesheet>
