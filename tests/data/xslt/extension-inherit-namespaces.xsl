<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:e="urn:e" extension-element-prefixes="e">
<!-- inherit-namespaces is ignored on an extension instruction -->
<xsl:template match="/"><out><e:run xsl:inherit-namespaces="maybe"><xsl:fallback><ok/></xsl:fallback></e:run><e:run xsl:inherit-namespaces="false"><xsl:fallback><ok2/></xsl:fallback></e:run></out></xsl:template>
</xsl:stylesheet>
