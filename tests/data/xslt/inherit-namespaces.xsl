<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- inherit-namespaces="yes" in each spelling -->
<xsl:template match="/"><xsl:variable name="v"><xsl:copy select="/*" inherit-namespaces="true"><c/></xsl:copy><xsl:copy select="/*" inherit-namespaces=" 1 "><c/></xsl:copy><xsl:element name="e" inherit-namespaces="yes" namespace="urn:q"><c/></xsl:element><r xsl:inherit-namespaces="true" xmlns:s="urn:s"><c/></r></xsl:variable><out><xsl:value-of select="$v/*/c ! string-join(sort(in-scope-prefixes(.)), ',')" separator="|"/></out></xsl:template>
</xsl:stylesheet>
